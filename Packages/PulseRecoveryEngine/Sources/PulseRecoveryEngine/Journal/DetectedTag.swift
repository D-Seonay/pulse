import Foundation
import PulseDomain

/// Un tag de soirée déduit des séances, jamais enregistré : recalculé à chaque lecture (issue #144).
public enum DetectedTag: String, Sendable, CaseIterable, Identifiable {
    /// Une séance terminée à 20 h ou plus tard.
    case lateWorkout
    /// Une musculation à RPE global de 9 ou plus, ou de plus de 90 minutes.
    case hardSession
    /// Une course de 15 km ou plus, ou de plus de 90 minutes.
    case longRun

    public var id: String { rawValue }

    static let lateHour = 20
    static let longMinutes = 90.0
    static let hardRPE = 9.0
    static let longRunMeters = 15_000.0

    /// Les tags détectés par soirée (minuit du jour où la séance a commencé), à partir des séances terminées.
    public static func evenings(of sessions: [WorkoutSession], calendar: Calendar) -> [Date: Set<DetectedTag>] {
        var result: [Date: Set<DetectedTag>] = [:]
        for session in sessions where session.status == .completed {
            let tags = detected(in: session, calendar: calendar)
            guard !tags.isEmpty else { continue }
            result[calendar.startOfDay(for: session.startedAt), default: []].formUnion(tags)
        }
        return result
    }

    static func detected(in session: WorkoutSession, calendar: Calendar) -> Set<DetectedTag> {
        var tags = Set<DetectedTag>()
        let minutes = session.durationMinutes
            ?? session.endedAt.map { $0.timeIntervalSince(session.startedAt) / 60 } ?? 0
        let end = session.endedAt ?? session.startedAt.addingTimeInterval(minutes * 60)
        let startDay = calendar.startOfDay(for: session.startedAt)
        if calendar.startOfDay(for: end) > startDay || calendar.component(.hour, from: end) >= lateHour {
            tags.insert(.lateWorkout)
        }
        switch session.kind {
        case .strength:
            if (session.overallRPE ?? 0) >= hardRPE || minutes > longMinutes { tags.insert(.hardSession) }
        case .run:
            if (session.distanceMeters ?? 0) >= longRunMeters || minutes > longMinutes { tags.insert(.longRun) }
        case .ride:
            break
        }
        return tags
    }
}

/// Ce qui marque une soirée : un tag saisi dans le journal, ou détecté à partir des séances.
public enum ImpactFactor: Hashable, Sendable, Identifiable {
    case journal(JournalTag)
    case detected(DetectedTag)

    public var id: String {
        switch self {
        case .journal(let tag): "journal.\(tag.rawValue)"
        case .detected(let tag): "detected.\(tag.rawValue)"
        }
    }

    /// Les tags saisis dans l'ordre du catalogue (sans « Rien de particulier »), puis les tags détectés.
    public static var all: [ImpactFactor] {
        JournalTag.notable.map(ImpactFactor.journal) + DetectedTag.allCases.map(ImpactFactor.detected)
    }

    /// Ce qui marque chaque soirée : les tags du journal (sans « Rien de particulier ») et les tags détectés.
    public static func evenings(entries: [JournalEntry], sessions: [WorkoutSession],
                                calendar: Calendar) -> [Date: Set<ImpactFactor>] {
        var result: [Date: Set<ImpactFactor>] = [:]
        for entry in entries {
            let tags = entry.tags.filter { $0 != .nothing }.map(ImpactFactor.journal)
            guard !tags.isEmpty else { continue }
            result[calendar.startOfDay(for: entry.day), default: []].formUnion(tags)
        }
        for (day, tags) in DetectedTag.evenings(of: sessions, calendar: calendar) {
            result[day, default: []].formUnion(tags.map(ImpactFactor.detected))
        }
        return result
    }
}
