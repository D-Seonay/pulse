import Foundation
import PulseDomain
import PulseRecoveryEngine

/// An exercise's strength line: its current record and the set that gave it.
public struct StrengthRecordLine: Sendable, Equatable, Identifiable {
    public var exercise: ExerciseReference
    public var name: String
    /// `.estimatedOneRepMax`, or `.repsAtWeight` for an exercise without a 1RM (bodyweight).
    public var kind: RecordKind
    public var value: Double
    /// The original set, found by `setID`; `nil` if it is no longer in the history.
    public var weightKg: Double?
    public var reps: Int?
    public var date: Date
    /// The gap with the best record before the period; `nil` without an earlier record or if the current one is the earlier one.
    public var gain: Double?
    public var isNew: Bool

    public var id: ExerciseReference { exercise }

    public init(exercise: ExerciseReference, name: String, kind: RecordKind, value: Double, weightKg: Double?, reps: Int?,
                date: Date, gain: Double?, isNew: Bool) {
        self.exercise = exercise
        self.name = name
        self.kind = kind
        self.value = value
        self.weightKg = weightKg
        self.reps = reps
        self.date = date
        self.gain = gain
        self.isNew = isNew
    }
}

public enum RunDistance: Double, CaseIterable, Sendable {
    case fiveK = 5_000
    case tenK = 10_000
    case half = 21_097.5
}

/// The best time over a distance: the best continuous segment of a run when its track (Pulse) or its distance samples (Apple
/// Health) gave it, otherwise the time of the outing scaled to its mean pace.
public struct RunBest: Sendable, Equatable, Identifiable {
    public var distance: RunDistance
    public var seconds: Double?
    /// The start of the outing that gives the time.
    public var date: Date?
    public var isNew: Bool
    /// True if the time comes from a real segment of the run; false if it is scaled to the outing's mean pace.
    public var isSegment: Bool

    public var id: RunDistance { distance }

    public init(distance: RunDistance, seconds: Double?, date: Date?, isNew: Bool, isSegment: Bool = false) {
        self.distance = distance
        self.seconds = seconds
        self.date = date
        self.isNew = isNew
        self.isSegment = isSegment
    }
}

/// The Records view: strength records (1RM or reps) and best run times (spec M7 §10).
/// A record ignores the period; it only serves to mark what was beaten within it.
public struct RecordStats: Sendable, Equatable {
    public static let mainLifts: [String] = ["back-squat-barbell", "bench-press-barbell", "deadlift-barbell", "overhead-press-barbell"]
    /// An exercise outside the four base lifts appears from this number of finished sessions.
    public static let minimumSessions = 5
    /// The number of lifts on the Profile wall.
    public static let wallSize = 4

    public var strength: [StrengthRecordLine]
    /// Always three lines, one per distance, in the order of `RunDistance.allCases`.
    public var runs: [RunBest]
    /// The recently beaten records, 10 lines at most, grouped by day, from the most recent to the oldest (rep tiers included).
    public var recent: [RecentRecordDay]

    public init(strength: [StrengthRecordLine], runs: [RunBest], recent: [RecentRecordDay] = []) {
        self.strength = strength
        self.runs = runs
        self.recent = recent
    }

    // swiftlint:disable:next function_parameter_count
    public static func make(records: [PersonalRecord], sessions: [WorkoutSession], directory: ExerciseDirectory,
                            period: StatsPeriod, now: Date, calendar: Calendar,
                            runEfforts: [UUID: RunBestEfforts] = [:]) -> RecordStats {
        // `runEfforts`: the best segments already computed for the runs (cache filled during the day's run), by session.
        let interval = period.interval(now: now, calendar: calendar)
        let timeline = RecordBook.compute(sessions: sessions.filter { $0.kind == .strength }, loadKind: directory.loadKind(of:),
                                          now: now).sessionRecords
        return RecordStats(
            strength: strengthLines(records: records, sessions: sessions, directory: directory, interval: interval),
            runs: runBests(sessions: sessions, efforts: runEfforts, interval: interval),
            recent: RecentRecords.days(from: timeline, directory: directory, calendar: calendar))
    }

    // MARK: - Strength

    private static func strengthLines(records: [PersonalRecord], sessions: [WorkoutSession], directory: ExerciseDirectory,
                                      interval: DateInterval) -> [StrengthRecordLine] {
        var exercises: [ExerciseReference] = []
        var byExercise: [ExerciseReference: [PersonalRecord]] = [:]
        for record in records {
            if byExercise[record.exercise] == nil { exercises.append(record.exercise) }
            byExercise[record.exercise, default: []].append(record)
        }
        let sets = Dictionary(
            sessions.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let lines = exercises.compactMap { exercise -> StrengthRecordLine? in
            guard let all = byExercise[exercise] else { return nil }
            let oneRepMaxes = all.filter { $0.kind == .estimatedOneRepMax }
            let candidates = oneRepMaxes.isEmpty ? all.filter { $0.kind == .repsAtWeight } : oneRepMaxes
            guard let current = best(of: candidates) else { return nil }
            let set = current.setID.flatMap { sets[$0] }
            return StrengthRecordLine(
                exercise: exercise, name: directory.name(of: exercise, fallback: current.exerciseName), kind: current.kind,
                value: current.value, weightKg: set?.actualWeightKg, reps: set?.actualReps, date: current.date,
                gain: gain(current: current, among: candidates, before: interval.start), isNew: contains(interval, current.date))
        }

        let main = mainLifts.compactMap { id in lines.first { $0.exercise == .content(id: id) } }
        let counts = sessionCounts(sessions)
        let others = lines
            .filter { line in
                !main.contains { $0.exercise == line.exercise } && (counts[line.exercise] ?? 0) >= minimumSessions
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return main + others
    }

    /// The greatest value; on a tie, the oldest (it was set first).
    private static func best(of records: [PersonalRecord]) -> PersonalRecord? {
        records.min { $0.value != $1.value ? $0.value > $1.value : $0.date < $1.date }
    }

    private static func gain(current: PersonalRecord, among records: [PersonalRecord], before start: Date) -> Double? {
        guard current.date >= start,
              let previous = best(of: records.filter { $0.date < start }) else { return nil }
        return current.value - previous.value
    }

    /// The number of finished sessions where the exercise has at least one non-warm-up set.
    /// The lifts of the Profile wall (#170), at most `wallSize`: the base lifts that have a record, in their order, then the most
    /// practiced exercises that have one (in finished sessions; on a tie, the most recent record). Someone who does legs on the leg
    /// press sees their press record there rather than an empty squat.
    public static func wall(_ strength: [StrengthRecordLine], sessions: [WorkoutSession]) -> [StrengthRecordLine] {
        let main = mainLifts.compactMap { id in strength.first { $0.exercise == .content(id: id) } }
        guard main.count < wallSize else { return Array(main.prefix(wallSize)) }
        let counts = sessionCounts(sessions)
        let others = strength
            .filter { line in !main.contains { $0.exercise == line.exercise } }
            .sorted { first, second in
                let (firstCount, secondCount) = (counts[first.exercise] ?? 0, counts[second.exercise] ?? 0)
                if firstCount != secondCount { return firstCount > secondCount }
                if first.date != second.date { return first.date > second.date }
                return first.name.localizedStandardCompare(second.name) == .orderedAscending
            }
        return main + others.prefix(wallSize - main.count)
    }

    private static func sessionCounts(_ sessions: [WorkoutSession]) -> [ExerciseReference: Int] {
        var counts: [ExerciseReference: Int] = [:]
        for session in sessions where session.status == .completed {
            for exercise in Set(session.sets.filter { $0.setType != .warmup }.map(\.exercise)) {
                counts[exercise, default: 0] += 1
            }
        }
        return counts
    }

    // MARK: - Run

    static func runBests(sessions: [WorkoutSession], efforts: [UUID: RunBestEfforts], interval: DateInterval) -> [RunBest] {
        let runs = sessions.filter { $0.kind == .run && $0.status == .completed }
        return RunDistance.allCases.map { distance in
            let timed = runs.compactMap { run in time(of: run, over: distance, segment: efforts[run.id]) }
            guard let winner = timed.min(by: { $0.seconds != $1.seconds ? $0.seconds < $1.seconds : $0.date < $1.date }) else {
                return RunBest(distance: distance, seconds: nil, date: nil, isNew: false)
            }
            return RunBest(distance: distance, seconds: winner.seconds, date: winner.date, isNew: contains(interval, winner.date),
                           isSegment: winner.isSegment)
        }
    }

    /// The time of an outing over `distance`: its best segment if known, otherwise its time scaled to the mean pace.
    /// Both are upper bounds of the real best segment (a segment read from a track without pauses may cross one): the shorter one is
    /// kept. `nil` if the outing is shorter than the distance.
    private static func time(of run: WorkoutSession, over distance: RunDistance, segment: RunBestEfforts?) -> RunTime? {
        var average: Double?
        if let meters = run.distanceMeters, meters >= distance.rawValue, let minutes = run.durationMinutes, minutes > 0 {
            average = minutes * 60 * distance.rawValue / meters
        }
        let best = segment?.seconds(for: distance.rawValue).flatMap { $0 > 0 ? $0 : nil }
        if let best, best <= average ?? .infinity { return RunTime(seconds: best, date: run.startedAt, isSegment: true) }
        return average.map { RunTime(seconds: $0, date: run.startedAt, isSegment: false) }
    }

    /// The time of an outing over a distance, and whether it comes from a real segment.
    private struct RunTime {
        var seconds: Double
        var date: Date
        var isSegment: Bool
    }

    private static func contains(_ interval: DateInterval, _ date: Date) -> Bool {
        interval.start <= date && date < interval.end
    }
}
