import Foundation
import PulseDomain

/// An evening tag deduced from sessions, never stored: recomputed on every read (issue #144).
public enum DetectedTag: String, Sendable, CaseIterable, Identifiable {
    /// A session finished at 20:00 or later.
    case lateWorkout
    /// A strength session with an overall RPE of 9 or more, or longer than 90 minutes; an activity with an RPE of 9 or more (a
    /// long golf round or hike is not hard for its length alone).
    case hardSession
    /// A run of 15 km or more, or longer than 90 minutes.
    case longRun

    public var id: String { rawValue }

    static let lateHour = 20
    static let longMinutes = 90.0
    static let hardRPE = 9.0
    static let longRunMeters = 15_000.0

    /// The tags detected per evening (midnight of the day the session started), from finished sessions.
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
        case .activity:
            if (session.overallRPE ?? 0) >= hardRPE { tags.insert(.hardSession) }
        case .ride:
            break
        }
        return tags
    }
}

/// What marks an evening: a tag entered in the journal, or detected from sessions.
public enum ImpactFactor: Hashable, Sendable, Identifiable {
    case journal(JournalTag)
    case detected(DetectedTag)

    public var id: String {
        switch self {
        case .journal(let tag): "journal.\(tag.rawValue)"
        case .detected(let tag): "detected.\(tag.rawValue)"
        }
    }

    /// The entered tags in catalog order (without « Rien de particulier »), then the detected tags.
    public static var all: [ImpactFactor] {
        JournalTag.notable.map(ImpactFactor.journal) + DetectedTag.allCases.map(ImpactFactor.detected)
    }

    /// What marks each evening: the journal tags (without « Rien de particulier ») and the detected tags.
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
