import Foundation
import PulseContent
import PulseDomain

/// Turns the link of a program into a program this version can save (design of 2026-12-26, §5.4): what it does not know
/// is left out and counted, every number is brought within the bounds of the editor, and everything gets an identifier
/// of its own. Nothing is stored here.
public struct ProgramLinkReader: Sendable {
    /// The bounds of the increment setting of an exercise, in kilograms.
    public static let incrementBounds = 0.25...20.0
    /// What a custom exercise gets when the link gives it no increment, or no rest.
    public static let defaultIncrementKg = 2.5
    public static let defaultRestSeconds = 90
    /// The effort of a row whose effort is not a number: the one the editor gives an exercise it adds.
    static let defaultRPE = 8.0
    private static let daysInAWeek = 7

    private let library: ContentLibrary

    public init(library: ContentLibrary) {
        self.library = library
    }

    /// Reads what follows `#` in the address of a shared program. A link with no day this version can take is unreadable.
    public func read(fragment: String, now: Date) -> ReceivedProgramReading {
        switch SharedProgramLink.read(fragment: fragment) {
        case .newer: return .newer
        case .unreadable: return .unreadable
        case .program(let content):
            guard let received = receive(content, now: now) else { return .unreadable }
            return .program(received)
        }
    }

    /// The program `content` describes, dated `now`; nil when no day is left.
    ///
    /// A run of a type this version does not know is left out with its weekdays, which become rest days. A row is left out
    /// when its exercise is not in the catalog, or is a custom exercise the link does not describe in a way this version
    /// can represent. Only the custom exercises a kept row uses are created.
    public func receive(_ content: SharedProgram, now: Date) -> ReceivedProgram? {
        var customExercises = ReceivedCustomExercises(content.customExercises, now: now)
        var droppedExercises = 0
        var droppedDays = 0
        var days: [RoutineDay] = []
        // Where each day of the link is in `days`; nil for a day that was left out.
        var positions: [Int?] = []
        for written in content.days {
            guard let day = day(written, order: days.count, customExercises: &customExercises, dropped: &droppedExercises) else {
                droppedDays += 1
                positions.append(nil)
                continue
            }
            positions.append(days.count)
            days.append(day)
        }
        guard !days.isEmpty else { return nil }
        let week: [UUID?] = (0..<Self.daysInAWeek).map { weekday in
            guard content.week.indices.contains(weekday), let index = content.week[weekday], positions.indices.contains(index),
                  let position = positions[index] else { return nil }
            return days[position].id
        }
        let name = SharedProgramLink.cleanName(content.name)
        let program = Program(name: name.isEmpty ? String(localized: "Programme reçu", bundle: .module) : name,
                              sessionsPerWeek: week.count { $0 != nil }, weekLayout: week, days: days, createdAt: now, updatedAt: now)
        return ReceivedProgram(program: program, customExercises: customExercises.created, droppedExercises: droppedExercises,
                               droppedDays: droppedDays)
    }

    // MARK: - Days

    /// Nil for a run of a type this version does not know. A strength day stays even when it loses every row.
    private func day(_ written: SharedProgramDay, order: Int, customExercises: inout ReceivedCustomExercises,
                     dropped: inout Int) -> RoutineDay? {
        let cleaned = SharedProgramLink.cleanName(written.name)
        let name = cleaned.isEmpty ? String(localized: "Séance", bundle: .module) : cleaned
        switch written.content {
        case .run(let run):
            guard let type = RunType(rawValue: run.type) else { return nil }
            // A distance that is not a number passes every bound: the run then has no distance.
            let kilometers = run.kilometers.flatMap { $0.isFinite ? $0 : nil }
            return RunDayEditor.normalized(RoutineDay(order: order, name: name, kind: .run, runType: type, runTargetMinutes: run.minutes,
                                                      runTargetKm: kilometers, runIntervals: run.intervals))
        case .strength(let rows):
            var exercises: [RoutineExercise] = []
            for row in rows {
                guard let exercise = exercise(row, order: exercises.count, customExercises: &customExercises) else {
                    dropped += 1
                    continue
                }
                exercises.append(exercise)
            }
            return RoutineEditor.normalized(RoutineDay(order: order, name: name, kind: .strength,
                                                       exercises: Self.withoutOversizedSupersets(exercises)))
        }
    }

    /// The rows without the groups that more than `RoutineEditor.maxSupersetSize` rows in a row share: the editor makes
    /// no such superset. `RoutineEditor.normalized` then removes the group of a row left alone and numbers the others from 1.
    private static func withoutOversizedSupersets(_ exercises: [RoutineExercise]) -> [RoutineExercise] {
        var result = exercises
        var start = 0
        while start < result.count {
            var end = start + 1
            while end < result.count, result[end].supersetGroup == result[start].supersetGroup { end += 1 }
            if result[start].supersetGroup != nil, end - start > RoutineEditor.maxSupersetSize {
                for position in start..<end { result[position].supersetGroup = nil }
            }
            start = end
        }
        return result
    }

    // MARK: - Exercises

    /// Nil for an exercise this version does not know. Every number is clamped before anything is computed from it: a link
    /// can hold whole numbers up to 2^53.
    private func exercise(_ row: SharedProgramExercise, order: Int, customExercises: inout ReceivedCustomExercises) -> RoutineExercise? {
        let reference: ExerciseReference
        let tracksDuration: Bool
        switch row.reference {
        case .catalog(let id):
            // A retired exercise is still in the catalog: the programs that already use it keep it.
            guard let exercise = library.exercise(id: id) else { return nil }
            reference = .content(id: id)
            tracksDuration = exercise.tracksDuration
        case .custom(let index):
            guard let exercise = customExercises.exercise(at: index) else { return nil }
            reference = .user(id: exercise.id)
            tracksDuration = exercise.tracksDuration
        }
        let bounds = tracksDuration ? RoutineRules.seconds : RoutineRules.reps
        let sets = Self.clamp(row.sets, RoutineRules.sets)
        var range = Self.range(row.repsMin, row.repsMax, within: bounds)
        var setTargets: [SetTarget]?
        // One range per set, for a number of sets the editor allows: anything else is not what the sender saw.
        if let written = row.setTargets, sets == row.sets, written.count == sets {
            let targets = written.map { Self.range($0.repsMin, $0.repsMax, within: bounds) }
            if let low = targets.map(\.repsMin).min(), let high = targets.map(\.repsMax).max() {
                setTargets = targets
                range = SetTarget(repsMin: low, repsMax: high)
            }
        }
        return RoutineExercise(order: order, exercise: reference, sets: sets, repsMin: range.repsMin, repsMax: range.repsMax,
                               targetRPE: Self.effort(row.targetRPE),
                               restSeconds: RoutineRules.routineRest(Self.clamp(row.restSeconds, RoutineRules.rest)),
                               supersetGroup: row.supersetGroup, setTargets: setTargets)
    }

    private static func range(_ low: Int, _ high: Int, within bounds: ClosedRange<Int>) -> SetTarget {
        SetTarget(repsMin: clamp(low, bounds), repsMax: clamp(high, bounds)).ordered
    }

    /// An effort within `RoutineRules.rpe`, on a step of `RoutineRules.rpeStep`.
    private static func effort(_ written: Double) -> Double {
        guard !written.isNaN else { return defaultRPE }
        let clamped = min(max(written, RoutineRules.rpe.lowerBound), RoutineRules.rpe.upperBound)
        return (clamped / RoutineRules.rpeStep).rounded() * RoutineRules.rpeStep
    }

    fileprivate static func clamp(_ value: Int, _ bounds: ClosedRange<Int>) -> Int {
        min(max(value, bounds.lowerBound), bounds.upperBound)
    }
}

/// The custom exercises of a link, each created the first time a kept row uses it.
private struct ReceivedCustomExercises {
    private let written: [SharedCustomExercise?]
    private let now: Date
    private var made: [Int: UserExercise] = [:]

    init(_ written: [SharedCustomExercise?], now: Date) {
        self.written = written
        self.now = now
    }

    /// The exercises in use, in the order of the link.
    var created: [UserExercise] {
        made.keys.sorted().compactMap { made[$0] }
    }

    /// The exercise a row points to, under an identifier of its own. Nil when the row points outside the custom exercises
    /// of the link, or to one this version cannot represent or name.
    mutating func exercise(at index: Int) -> UserExercise? {
        if let exercise = made[index] { return exercise }
        guard written.indices.contains(index), let shared = written[index] else { return nil }
        let name = SharedProgramLink.cleanName(shared.name)
        guard !name.isEmpty else { return nil }
        let secondaryMuscles = Set(shared.secondaryMuscles)
        let rest = ProgramLinkReader.clamp(shared.restSeconds ?? ProgramLinkReader.defaultRestSeconds, RoutineRules.rest)
        let exercise = UserExercise(
            name: name, primaryMuscle: shared.primaryMuscle,
            secondaryMuscles: Muscle.allCases.filter { $0 != shared.primaryMuscle && secondaryMuscles.contains($0) },
            equipment: shared.equipment, pattern: shared.pattern, region: shared.region, isUnilateral: shared.isUnilateral,
            defaultIncrementKg: Self.increment(shared.incrementKg), defaultRestSeconds: RoutineRules.routineRest(rest),
            loadKind: shared.loadKind, isCompound: shared.isCompound, tracksDuration: shared.tracksDuration, createdAt: now,
            updatedAt: now)
        made[index] = exercise
        return exercise
    }

    /// An increment within the bounds of its setting. It is not rounded: a step chosen in pounds is not a round number
    /// of kilograms.
    private static func increment(_ written: Double?) -> Double {
        guard let written, written.isFinite else { return ProgramLinkReader.defaultIncrementKg }
        return min(max(written, ProgramLinkReader.incrementBounds.lowerBound), ProgramLinkReader.incrementBounds.upperBound)
    }
}
