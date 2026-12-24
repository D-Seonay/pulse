import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// A rep zone of the loaded working sets.
public enum RepZone: String, CaseIterable, Sendable, Identifiable {
    /// 1 to 5 reps.
    case low
    /// 6 to 12 reps.
    case medium
    /// 13 reps and more.
    case high

    public var id: String { rawValue }

    public static func zone(of reps: Int) -> RepZone? {
        switch reps {
        case ...0: nil
        case 1...5: .low
        case 6...12: .medium
        default: .high
        }
    }
}

public struct RepZoneCount: Sendable, Equatable, Identifiable {
    public var zone: RepZone
    public var sets: Int

    public var id: RepZone { zone }

    public init(zone: RepZone, sets: Int) {
        self.zone = zone
        self.sets = sets
    }
}

public struct SetTypeCount: Sendable, Equatable, Identifiable {
    public var type: SetType
    public var sets: Int

    public var id: SetType { type }

    public init(type: SetType, sets: Int) {
        self.type = type
        self.sets = sets
    }
}

/// A routine and the number of sessions done with it over the period.
public struct RoutineCount: Sendable, Equatable, Identifiable {
    /// The title of its most recent session: a renamed routine keeps its name of the moment.
    public var name: String
    public var sessions: Int
    let key: String

    public var id: String { key }

    public init(name: String, sessions: Int, key: String? = nil) {
        self.name = name
        self.sessions = sessions
        self.key = key ?? name
    }
}

/// The Sessions view (Overload, `SPEC.md` §7.6): rep zones, sets by type, mean RPE and mean duration compared with the previous
/// period, most done routines, and rate of goals reached (§7.10). Only the finished strength sessions of the period; abandoned
/// sessions, runs and bike rides are not part of it.
public struct SessionStats: Sendable, Equatable {
    /// The rep zones only show from this number of sessions over the period.
    public static let minimumSessionsForZones = 3
    public static let maximumRoutines = 5

    public var sessionsInPeriod: Int
    /// The sessions counted over the previous period: without a rated set in it, the RPE has no gap, but the period exists.
    public var sessionsInPreviousPeriod: Int
    /// Always three zones, in the order of `RepZone.allCases`.
    public var repZones: [RepZoneCount]
    /// Always four types: normal, warm-up, drop, failure.
    public var setTypes: [SetTypeCount]
    /// The mean RPE of the rated non-warm-up sets; `nil` without a rated set over the period. `previous`: that of the previous
    /// period, `nil` without a rated set in it.
    public var averageRPE: StatsComparison?
    /// The mean duration of the sessions, in minutes; `nil` without a timed session over the period.
    public var averageMinutes: StatsComparison?
    /// The most done routines, 5 at most; free sessions are grouped under their title.
    public var routines: [RoutineCount]
    /// The exercises that reached their goal of the day over those that had one, all sessions of the period added.
    public var goals: GoalTally

    public var showsRepZones: Bool { sessionsInPeriod >= Self.minimumSessionsForZones }

    public init(sessionsInPeriod: Int, repZones: [RepZoneCount], setTypes: [SetTypeCount], averageRPE: StatsComparison?,
                averageMinutes: StatsComparison?, routines: [RoutineCount], goals: GoalTally, sessionsInPreviousPeriod: Int = 0) {
        self.sessionsInPeriod = sessionsInPeriod
        self.sessionsInPreviousPeriod = sessionsInPreviousPeriod
        self.repZones = repZones
        self.setTypes = setTypes
        self.averageRPE = averageRPE
        self.averageMinutes = averageMinutes
        self.routines = routines
        self.goals = goals
    }

    /// `rpeHidden`: the exercises whose detail screen turns RPE off (Overload, `SPEC.md` §7.8). Their recorded RPEs are hidden from
    /// the mean RPE, not erased: turned back on, they return to it.
    public static func make(sessions: [WorkoutSession], directory: ExerciseDirectory, period: StatsPeriod, now: Date,
                            calendar: Calendar, rpeHidden: Set<ExerciseReference> = []) -> SessionStats {
        let counted = sessions.filter { $0.kind == .strength && $0.status == .completed }
        let current = within(period.interval(now: now, calendar: calendar), counted)
        let previous = within(period.previousInterval(now: now, calendar: calendar), counted)
        let loadKind = directory.loadKind(of:)
        var goals = GoalTally()
        for session in current { goals += SessionGoals.tally(of: session.sets, loadKind: loadKind) }
        return SessionStats(
            sessionsInPeriod: current.count,
            repZones: repZones(of: current, loadKind: loadKind),
            setTypes: setTypes(of: current),
            averageRPE: comparison(averageRPE(of: current, hiding: rpeHidden), averageRPE(of: previous, hiding: rpeHidden)),
            averageMinutes: comparison(averageMinutes(of: current), averageMinutes(of: previous)),
            routines: routines(of: current),
            goals: goals,
            sessionsInPreviousPeriod: previous.count)
    }

    private static func within(_ interval: DateInterval, _ sessions: [WorkoutSession]) -> [WorkoutSession] {
        sessions.filter { interval.start <= $0.startedAt && $0.startedAt < interval.end }
    }

    private static func comparison(_ value: Double?, _ previous: Double?) -> StatsComparison? {
        value.map { StatsComparison(value: $0, previous: previous) }
    }

    /// The loaded working sets: non-warm-up, with reps, with an external load or weighted on bodyweight. Assistance and bodyweight
    /// alone are not a load.
    private static func repZones(of sessions: [WorkoutSession], loadKind: (ExerciseReference) -> LoadKind) -> [RepZoneCount] {
        var counts: [RepZone: Int] = [:]
        for set in sessions.flatMap(\.sets) where set.setType != .warmup && (set.actualWeightKg ?? 0) > 0 {
            guard loadKind(set.exercise) != .assisted, let zone = RepZone.zone(of: set.actualReps ?? 0) else { continue }
            counts[zone, default: 0] += 1
        }
        return RepZone.allCases.map { RepZoneCount(zone: $0, sets: counts[$0] ?? 0) }
    }

    private static func setTypes(of sessions: [WorkoutSession]) -> [SetTypeCount] {
        let sets = sessions.flatMap(\.sets)
        return [SetType.working, .warmup, .drop, .failure].map { type in
            SetTypeCount(type: type, sets: sets.filter { $0.setType == type }.count)
        }
    }

    private static func averageRPE(of sessions: [WorkoutSession], hiding hidden: Set<ExerciseReference>) -> Double? {
        let rpes = sessions.flatMap(\.sets).filter { $0.setType != .warmup && !hidden.contains($0.exercise) }.compactMap(\.rpe)
        return rpes.isEmpty ? nil : rpes.reduce(0, +) / Double(rpes.count)
    }

    /// The recorded duration, otherwise the gap between start and end; a session without a duration does not enter the mean.
    private static func averageMinutes(of sessions: [WorkoutSession]) -> Double? {
        let minutes = sessions.compactMap { session -> Double? in
            let minutes = session.durationMinutes ?? session.endedAt.map { $0.timeIntervalSince(session.startedAt) / 60 }
            return minutes.flatMap { $0 > 0 ? $0 : nil }
        }
        return minutes.isEmpty ? nil : minutes.reduce(0, +) / Double(minutes.count)
    }

    /// One routine per program day; without a program day (free session, Hevy import), by title. From the largest number of
    /// sessions to the smallest; on a tie, the most recent first.
    private struct RoutineGroup {
        var name: String
        var count = 0
        var last = Date.distantPast
    }

    private static func routines(of sessions: [WorkoutSession]) -> [RoutineCount] {
        var groups: [String: RoutineGroup] = [:]
        for session in sessions {
            let title = session.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = session.routineDayID.map { "day:\($0.uuidString)" } ?? "title:\(title.lowercased())"
            var group = groups[key] ?? RoutineGroup(name: title)
            group.count += 1
            if session.startedAt > group.last {
                group.last = session.startedAt
                group.name = title
            }
            groups[key] = group
        }
        return groups
            .sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.value.last > $1.value.last }
            .prefix(maximumRoutines)
            .map { RoutineCount(name: $0.value.name, sessions: $0.value.count, key: $0.key) }
    }
}
