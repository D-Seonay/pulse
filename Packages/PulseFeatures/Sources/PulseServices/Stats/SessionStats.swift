import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Une zone de répétitions des séries de travail chargées.
public enum RepZone: String, CaseIterable, Sendable, Identifiable {
    /// 1 à 5 répétitions.
    case low
    /// 6 à 12 répétitions.
    case medium
    /// 13 répétitions et plus.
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

/// Une routine et le nombre de séances faites avec elle sur la période.
public struct RoutineCount: Sendable, Equatable, Identifiable {
    /// Le titre de sa séance la plus récente : une routine renommée garde son nom du moment.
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

/// La vue Séances (Overload, `SPEC.md` §7.6) : zones de répétitions, séries par type, RPE moyen et durée moyenne comparés à la
/// période précédente, routines les plus faites, et taux d'objectifs atteints (§7.10). Les séances de musculation terminées de
/// la période seulement ; les abandons, les courses et les vélos n'en font pas partie.
public struct SessionStats: Sendable, Equatable {
    /// Les zones de répétitions ne s'affichent qu'à partir de ce nombre de séances sur la période.
    public static let minimumSessionsForZones = 3
    public static let maximumRoutines = 5

    public var sessionsInPeriod: Int
    /// Les séances comptées sur la période précédente : sans série notée dedans, le RPE n'a pas d'écart, mais la période
    /// existe.
    public var sessionsInPreviousPeriod: Int
    /// Toujours trois zones, dans l'ordre de `RepZone.allCases`.
    public var repZones: [RepZoneCount]
    /// Toujours quatre types : normale, échauffement, dégressive, échec.
    public var setTypes: [SetTypeCount]
    /// Le RPE moyen des séries notées hors échauffement ; `nil` sans série notée sur la période. `previous` : celui de la
    /// période précédente, `nil` sans série notée dedans.
    public var averageRPE: StatsComparison?
    /// La durée moyenne des séances, en minutes ; `nil` sans séance chronométrée sur la période.
    public var averageMinutes: StatsComparison?
    /// Les routines les plus faites, 5 au plus ; les séances libres sont regroupées sous leur titre.
    public var routines: [RoutineCount]
    /// Les exercices qui ont atteint leur objectif du jour sur ceux qui en avaient un, toutes séances de la période ajoutées.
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

    /// `rpeHidden` : les exercices dont la fiche coupe le RPE (Overload, `SPEC.md` §7.8). Leurs RPE enregistrés sont masqués
    /// du RPE moyen, pas effacés : réactivés, ils y reviennent.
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

    /// Les séries de travail chargées : hors échauffement, avec des répétitions, en charge externe ou lestées au poids du corps.
    /// L'assistance et le poids du corps seul ne sont pas une charge.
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

    /// La durée enregistrée, sinon l'écart entre le début et la fin ; une séance sans durée n'entre pas dans la moyenne.
    private static func averageMinutes(of sessions: [WorkoutSession]) -> Double? {
        let minutes = sessions.compactMap { session -> Double? in
            let minutes = session.durationMinutes ?? session.endedAt.map { $0.timeIntervalSince(session.startedAt) / 60 }
            return minutes.flatMap { $0 > 0 ? $0 : nil }
        }
        return minutes.isEmpty ? nil : minutes.reduce(0, +) / Double(minutes.count)
    }

    /// Une routine par jour de programme ; sans jour de programme (séance libre, import Hevy), par titre. Du plus grand nombre
    /// de séances au plus petit ; à égalité, la plus récente d'abord.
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
