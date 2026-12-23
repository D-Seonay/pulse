import Foundation
import PulseContent
import PulseDomain

/// An exercise name from the export, with what it becomes at import.
public struct HevyNameSummary: Sendable, Equatable, Identifiable {
    public let name: String
    /// The number of sessions to import that contain it.
    public let sessionCount: Int
    /// The number of sets to import that carry it.
    public let setCount: Int
    /// All its sets have neither load nor reps but a duration or a distance.
    public let isCardio: Bool
    /// The name is in the content mapping table (regardless of the choice kept).
    public let isSure: Bool
    public let choice: HevyMappingChoice

    public var id: String { name }
}

/// What the import will do: new sessions, duplicates discarded, cardio, and the proposed choice for each exercise name.
public struct HevyImportPreview: Sendable, Equatable {
    public let newWorkouts: [HevyWorkout]
    public let duplicateCount: Int
    /// The new cardio-only sessions (no row with a load or reps): they are not imported (spec M4 §13.2).
    public let cardioOnlyWorkoutCount: Int
    /// The cardio rows of the new sessions.
    public let cardioSetCount: Int
    /// From the start of the first new session to the start of the last; `nil` without a new session.
    public let period: ClosedRange<Date>?
    public let names: [HevyNameSummary]
    /// The sessions in the database recognized as the import of an export session: the import does not count them a second time
    /// when it rechecks duplicates (`HevyDuplicates`).
    let matchedSessionIDs: Set<UUID>
}

public enum HevyImportPlanner {
    public static func preview(rows: [HevyRow], existing: [WorkoutSession], library: ContentLibrary, userExercises: [UserExercise],
                               remembered: [String: HevyMappingChoice]) throws -> HevyImportPreview {
        guard !rows.isEmpty else { throw HevyImportError.empty }
        let workouts = HevyWorkouts.group(rows)
        let matches = HevyDuplicates.matches(workouts, in: existing)
        let unseen = zip(workouts, matches).filter { $0.1 == nil }.map(\.0)
        let fresh = unseen.filter { !isCardioOnly($0) }
        let resolver = Resolver(library: library, userExercises: userExercises, remembered: remembered)
        let names = summaries(of: fresh, resolver: resolver)
        let cardioNames = Set(names.filter(\.isCardio).map(\.name))
        let starts = fresh.map(\.startedAt)
        return HevyImportPreview(
            newWorkouts: fresh, duplicateCount: workouts.count - unseen.count, cardioOnlyWorkoutCount: unseen.count - fresh.count,
            cardioSetCount: fresh.reduce(0) { total, workout in
                total + workout.exercises.filter { cardioNames.contains($0.name) }.reduce(0) { $0 + $1.sets.count }
            },
            period: starts.min().flatMap { first in starts.max().map { first...$0 } }, names: names,
            matchedSessionIDs: Set(matches.compactMap { $0 }))
    }

    /// A cardio row: neither load nor reps, but a duration or a distance.
    private static func isCardioRow(_ row: HevyRow) -> Bool {
        (row.weightKg ?? 0) <= 0 && (row.reps ?? 0) <= 0 && ((row.durationSeconds ?? 0) > 0 || (row.distanceKm ?? 0) > 0)
    }

    /// A cardio-only session: no row with a load or reps, and at least one cardio row. A session whose rows are all empty is
    /// not one: it stays to import, and the import counts it among the sessions without a kept exercise.
    private static func isCardioOnly(_ workout: HevyWorkout) -> Bool {
        let rows = workout.exercises.flatMap(\.sets)
        return rows.allSatisfy { (row: HevyRow) in (row.weightKg ?? 0) <= 0 && (row.reps ?? 0) <= 0 } && rows.contains(where: isCardioRow)
    }

    private static func summaries(of workouts: [HevyWorkout], resolver: Resolver) -> [HevyNameSummary] {
        var sets: [String: [HevyRow]] = [:]
        var sessions: [String: Int] = [:]
        for workout in workouts {
            for name in Set(workout.exercises.map(\.name)) { sessions[name, default: 0] += 1 }
            for block in workout.exercises { sets[block.name, default: []].append(contentsOf: block.sets) }
        }
        return sets.map { name, rows in
            let isCardio = rows.allSatisfy(isCardioRow)
            let sure = resolver.sureContentID(forHevyName: name)
            return HevyNameSummary(name: name, sessionCount: sessions[name] ?? 0, setCount: rows.count, isCardio: isCardio,
                                   isSure: sure != nil,
                                   choice: resolver.choice(for: name, sureContentID: sure, isCardio: isCardio))
        }
        .sorted { lhs, rhs in
            if lhs.sessionCount != rhs.sessionCount { return lhs.sessionCount > rhs.sessionCount }
            let (left, right) = (SearchText.fold(lhs.name), SearchText.fold(rhs.name))
            return left == right ? lhs.name < rhs.name : left < right
        }
    }

    private struct Resolver {
        let library: ContentLibrary
        let userExercises: [UserExercise]
        let remembered: [String: HevyMappingChoice]

        /// The content exercise that the table maps to the name, if it exists and is not removed.
        func sureContentID(forHevyName name: String) -> String? {
            library.exerciseID(forHevyName: name).flatMap { isLive(contentID: $0) ? $0 : nil }
        }

        /// In order: the remembered choice if it still designates an exercise, the sure match, the custom exercise of the same
        /// folded name, `.ignore` for cardio, otherwise the creation of a guessed exercise.
        func choice(for name: String, sureContentID: String?, isCardio: Bool) -> HevyMappingChoice {
            if let choice = remembered[name], stands(choice) { return choice }
            if let sureContentID { return .content(id: sureContentID) }
            let folded = SearchText.fold(name)
            if let user = userExercises.first(where: { !$0.isArchived && SearchText.fold($0.name) == folded }) {
                return .user(id: user.id)
            }
            return isCardio ? .ignore : .create(HevyNameGuesser.draft(for: name))
        }

        private func isLive(contentID: String) -> Bool {
            library.exercise(id: contentID).map { !$0.retired } ?? false
        }

        /// An archived custom exercise counts: it still exists.
        private func stands(_ choice: HevyMappingChoice) -> Bool {
            switch choice {
            case .content(let id): isLive(contentID: id)
            case .user(let id): userExercises.contains { $0.id == id }
            case .create, .ignore: true
            }
        }
    }
}
