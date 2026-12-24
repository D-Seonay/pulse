import Foundation
import PulseDomain

/// Tests only (#216). The same checks for a real SwiftData repository and its in-memory fake: each function starts from
/// an empty repository and returns the differences found, none when the repository follows the contract. They do not
/// read `updatedAt`: the real repository sets the write time there, the fake keeps the one it is given, so that the
/// service tests compare it to their clock.
public enum RepositoryContract {
    private static let t0 = Date(timeIntervalSince1970: 1_794_700_000)
    private static let day: TimeInterval = 86_400

    private struct Report {
        var violations: [String] = []

        mutating func expect(_ condition: Bool, _ message: String) {
            if !condition { violations.append(message) }
        }

        mutating func expect(_ conditions: [Bool], _ message: String) {
            expect(conditions.allSatisfy { $0 }, message)
        }
    }

    /// Custom exercises: sort by name (like Finder, ignoring case and accents) then by creation date, archived ones
    /// filtered, deletion that removes the exercise, rewrite that brings it back.
    public static func userExercises(_ repository: any UserExerciseRepository) async throws -> [String] {
        var report = Report()
        func exercise(_ name: String, created: Double, archived: Bool = false) -> UserExercise {
            UserExercise(name: name, primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .machine, pattern: .horizontalPull,
                         region: .upper, isUnilateral: false, defaultIncrementKg: 2.5, defaultRestSeconds: 90, isArchived: archived,
                         createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        // Created in the reverse order of the names: a sort by date first would return them backwards.
        let zercher = exercise("Zercher", created: 0)
        let bench10 = exercise("Banc 10", created: 1)
        let bench2 = exercise("Banc 2", created: 2)
        let ecarte = exercise("écarté", created: 3)
        let abs = exercise("abdos", created: 4, archived: true)
        let twin = exercise("Banc 2", created: 5)
        for saved in [zercher, bench10, bench2, ecarte, abs, twin] { try await repository.save(saved) }
        let all = try await repository.all(includeArchived: true).map(\.id)
        report.expect(all == [abs.id, bench2.id, twin.id, bench10.id, ecarte.id, zercher.id],
                      "custom exercises: sorted by name then date expected")
        report.expect(try await repository.all(includeArchived: false).map(\.id) == [bench2.id, twin.id, bench10.id, ecarte.id, zercher.id],
                      "custom exercises: the archived ones are filtered out")
        try await repository.delete(id: bench2.id)
        try await repository.delete(id: UUID())
        report.expect(try await repository.all(includeArchived: true).contains { $0.id == bench2.id } == false,
                      "custom exercises: a deleted exercise is no longer returned")
        var renamed = bench2
        renamed.name = "Arraché"
        try await repository.save(renamed)
        try await repository.save(renamed)
        let after = try await repository.all(includeArchived: true)
        report.expect([after.filter { $0.id == bench2.id }.count == 1, after.first?.id == abs.id,
                       after.dropFirst().first?.id == bench2.id],
                      "custom exercises: rewritten after deletion, the exercise comes back only once, in its place")
        return report.violations
    }

    /// Sessions: sort by start then creation, `[from, to)` bounds, deletion, rewrite, read by exercise and start of the
    /// history.
    public static func workouts(_ repository: any WorkoutRepository) async throws -> [String] {
        var report = Report()
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let squat = ExerciseReference.content(id: "back-squat-barbell")
        func session(_ offset: Double, created: Double = 0, _ exercises: [ExerciseReference]) -> WorkoutSession {
            let sets = exercises.enumerated().map {
                WorkoutSet(order: $0.offset, exercise: $0.element, exerciseName: "Exercice", setType: .working, actualWeightKg: 60,
                           actualReps: 5)
            }
            return WorkoutSession(startedAt: t0.addingTimeInterval(offset * day), kind: .strength, source: .pulse, status: .completed,
                                  title: "Séance", sets: sets, createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        let late = session(2, [squat])
        let twinB = session(0, created: 2, [bench, squat])
        let twinA = session(0, created: 1, [bench])
        let middle = session(1, [bench])
        for saved in [late, twinB, twinA, middle] { try await repository.save(saved) }
        let all = try await repository.sessions(from: .distantPast, to: .distantFuture)
        report.expect(all.map(\.id) == [twinA.id, twinB.id, middle.id, late.id], "sessions: sorted by start then creation expected")
        report.expect(try await repository.sessions(from: t0, to: t0.addingTimeInterval(2 * day)).map(\.id)
            == [twinA.id, twinB.id, middle.id], "sessions: the upper bound is excluded, the lower one included")
        report.expect([try await repository.sessionHeaders(from: .distantPast, to: .distantFuture).map(\.id) == all.map(\.id),
            try await repository.sessionHeaders(from: .distantPast, to: .distantFuture).allSatisfy { $0.sets.isEmpty }],
                      "sessions: the headers are the same sessions without sets")
        report.expect(try await repository.sessions(containing: [squat], from: .distantPast, to: .distantFuture).map(\.id)
            == [twinB.id, late.id], "sessions: the read by exercise returns the exercise's sessions, in order")
        report.expect([try await repository.sessions(containing: [bench], from: .distantPast, to: .distantFuture).first?.sets.count == 1,
            try await repository.sessions(containing: [squat], from: t0, to: t0.addingTimeInterval(day)).first?.sets.count == 2],
                      "sessions: the read by exercise returns whole sessions, within the window")
        report.expect([try await repository.oldestRecordedStart() == t0,
            try await repository.oldestRecordedStart(before: .distantFuture, excluding: twinA.id) == t0,
            try await repository.oldestRecordedStart(before: t0, excluding: nil) == nil],
                      "sessions: the start of the history follows the bound and the exclusion")
        try await repository.delete(id: twinA.id)
        try await repository.delete(id: UUID())
        report.expect([try await repository.session(id: twinA.id) == nil,
            try await repository.sessions(from: .distantPast, to: .distantFuture).map(\.id) == [twinB.id, middle.id, late.id]],
                      "sessions: a deleted session is no longer returned")
        report.expect(try await repository.lastSets(for: bench, startedBefore: t0.addingTimeInterval(day)).count == 1,
                      "sessions: the last time ignores the deleted session")
        try await repository.save(twinA)
        report.expect([try await repository.sessions(from: .distantPast, to: .distantFuture).map(\.id) == all.map(\.id),
            try await repository.session(id: twinA.id)?.sets.count == 1],
                      "sessions: rewritten after deletion, the session comes back with its sets")
        return report.violations
    }

    /// Supplements and intakes: sorts, archives, intake window, deletions.
    public static func supplements(_ repository: any SupplementRepository) async throws -> [String] {
        var report = Report()
        func supplement(_ name: String, order: Int, created: Double, archived: Bool = false) -> Supplement {
            Supplement(name: name, form: .powder, dose: 5, unit: .gram, timing: .afterWorkout, days: .custom, isArchived: archived,
                       order: order, createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        let second = supplement("Créatine", order: 1, created: 0)
        let twin = supplement("Zinc", order: 0, created: 2)
        let first = supplement("Magnésium", order: 0, created: 1)
        let archived = supplement("Caféine", order: 2, created: 0, archived: true)
        for saved in [second, twin, first, archived] { try await repository.save(saved) }
        report.expect(try await repository.supplements(includeArchived: true).map(\.id) == [first.id, twin.id, second.id, archived.id],
                      "supplements: sorted by order then creation expected")
        report.expect(try await repository.supplements(includeArchived: false).map(\.id) == [first.id, twin.id, second.id],
                      "supplements: the archived ones are filtered out")
        func intake(_ offset: Double, created: Double = 0) -> SupplementIntake {
            SupplementIntake(supplementID: first.id, takenAt: t0.addingTimeInterval(offset * day), dose: 5,
                             createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        let (later, sameB, sameA) = (intake(1), intake(0, created: 2), intake(0, created: 1))
        for saved in [later, sameB, sameA] { try await repository.save(saved) }
        report.expect(try await repository.intakes(from: .distantPast, to: .distantFuture).map(\.id) == [sameA.id, sameB.id, later.id],
                      "intakes: sorted by time then creation expected")
        report.expect(try await repository.intakes(from: t0, to: t0.addingTimeInterval(day)).map(\.id) == [sameA.id, sameB.id],
                      "intakes: the upper bound is excluded, the lower one included")
        try await repository.delete(intakeID: sameA.id)
        try await repository.delete(id: first.id)
        report.expect([try await repository.intakes(from: .distantPast, to: .distantFuture).map(\.id) == [sameB.id, later.id],
            try await repository.supplements(includeArchived: true).map(\.id) == [twin.id, second.id, archived.id]],
                      "supplements: a deleted intake or supplement is no longer returned, its other intakes stay")
        try await repository.save(first)
        report.expect(try await repository.supplements(includeArchived: true).map(\.id) == [first.id, twin.id, second.id, archived.id],
                      "supplements: rewritten after deletion, the supplement comes back in its place")
        return report.violations
    }

    /// Records: newest to oldest, filter by exercise, deletion, full replacement or limited to some exercises (a record with
    /// the same set, type and load keeps its identifier).
    public static func personalRecords(_ repository: any PersonalRecordRepository) async throws -> [String] {
        var report = Report()
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let squat = ExerciseReference.user(id: UUID())
        let (setA, setB, setC) = (UUID(), UUID(), UUID())
        func record(_ exercise: ExerciseReference, set: UUID, _ kind: RecordKind, _ value: Double, on offset: Double) -> PersonalRecord {
            PersonalRecord(exercise: exercise, exerciseName: "Exercice", kind: kind, value: value,
                           date: t0.addingTimeInterval(offset * day), sessionID: UUID(), setID: set, createdAt: t0, updatedAt: t0)
        }
        let old = record(bench, set: setA, .maxWeight, 70, on: 0)
        let estimate = record(bench, set: setA, .estimatedOneRepMax, 90, on: 1)
        let other = record(squat, set: setB, .maxWeight, 120, on: 2)
        for saved in [old, other, estimate] { try await repository.save(saved) }
        report.expect(try await repository.records(for: nil).map(\.id) == [other.id, estimate.id, old.id],
                      "records: most recent to oldest expected")
        report.expect(try await repository.records(for: bench).map(\.id) == [estimate.id, old.id], "records: filter by exercise")
        try await repository.replace(with: [record(bench, set: setA, .maxWeight, 75, on: 0),
                                            record(bench, set: setC, .maxWeight, 80, on: 3),
                                            record(squat, set: setC, .maxWeight, 999, on: 3)], for: [bench])
        let benchRecords = try await repository.records(for: bench)
        report.expect(benchRecords.count == 2 && benchRecords.last?.id == old.id && benchRecords.last?.value == 75,
                      "records: the scoped replacement keeps the identifier of the record with the same key and removes the others")
        report.expect([try await repository.records(for: squat).map(\.id) == [other.id],
            try await repository.records(for: squat).first?.value == 120],
                      "records: the scoped replacement does not touch the other exercises")
        try await repository.replaceAll(with: [record(squat, set: setB, .maxWeight, 125, on: 2)])
        let all = try await repository.records(for: nil)
        report.expect(all.map(\.id) == [other.id] && all.first?.value == 125, "records: the full replacement removes the absent ones")
        try await repository.delete(id: other.id)
        report.expect(try await repository.records(for: nil).isEmpty, "records: a deleted record is no longer returned")
        return report.violations
    }

    /// Pains (#245): newest to oldest (start), rewrite that replaces the episode with the same identifier, deletion that
    /// removes it, unknown identifier with no effect.
    public static func painEpisodes(_ repository: any PainEpisodeRepository) async throws -> [String] {
        var report = Report()
        func episode(_ area: PainArea, started offset: Double) -> PainEpisode {
            PainEpisode(area: area, intensity: .pain, startedAt: t0.addingTimeInterval(offset * day), createdAt: t0, updatedAt: t0)
        }
        // Saved out of order: only the sort by start returns them in order.
        let knee = episode(.knees, started: 1)
        let shoulder = episode(.shoulders, started: 5)
        let back = episode(.lowerBack, started: 3)
        for saved in [knee, shoulder, back] { try await repository.save(saved) }
        report.expect(try await repository.episodes().map(\.id) == [shoulder.id, back.id, knee.id],
                      "pains: most recent to oldest expected")
        var healed = knee
        healed.intensity = .unusable
        healed.lastAskedAt = t0.addingTimeInterval(4 * day)
        healed.healedAt = t0.addingTimeInterval(6 * day)
        try await repository.save(healed)
        let read = try await repository.episodes()
        report.expect([read.count == 3, read.last?.id == knee.id, read.last?.intensity == .unusable,
                       read.last?.lastAskedAt == healed.lastAskedAt, read.last?.healedAt == healed.healedAt],
                      "pains: the rewrite replaces the episode with the same identifier")
        try await repository.delete(id: back.id)
        try await repository.delete(id: UUID())
        report.expect(try await repository.episodes().map(\.id) == [shoulder.id, knee.id],
                      "pains: a deleted episode is no longer returned")
        var cleared = healed
        cleared.healedAt = nil
        try await repository.save(cleared)
        report.expect(try await repository.episodes().last?.healedAt == nil, "pains: a removed healing reads back without a date")
        return report.violations
    }
}
