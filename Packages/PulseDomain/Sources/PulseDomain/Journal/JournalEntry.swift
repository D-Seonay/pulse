import Foundation

/// What the user notes about their evening, in one tap: what can weigh on the night and that the watch does not see (issue #139).
/// The catalog is fixed; the order of the cases is the display order. An unknown value (newer app version on another
/// device) is ignored when reading.
public enum JournalTag: String, Sendable, Codable, CaseIterable, Identifiable {
    case alcohol
    case stress
    case lateMeal
    case lateCaffeine
    case lateScreen
    case sick
    case travel
    case nap
    case soreness
    case disturbedNight
    /// « Rien de particulier »: an evening logged with nothing notable (issue #143). Exclusive with the other tags; it serves as
    /// the reference for deviations, with no deviation of its own.
    case nothing

    public var id: String { rawValue }

    /// The tags that describe something: all except `nothing`.
    public static var notable: [JournalTag] { allCases.filter { $0 != .nothing } }

    /// `next` made consistent: a newly chosen `nothing` removes the others; any other chosen tag removes `nothing`.
    public static func exclusive(_ next: Set<JournalTag>, previous: Set<JournalTag>) -> Set<JournalTag> {
        guard next.contains(.nothing) else { return next }
        if !previous.contains(.nothing) { return [.nothing] }
        let others = next.subtracting([.nothing])
        return others.isEmpty ? next : others
    }

    /// The tags read from raw values, without duplicates or unknown values, in catalog order.
    public static func ordered(_ raw: some Sequence<String>) -> [JournalTag] {
        let known = Set(raw.compactMap(JournalTag.init(rawValue:)))
        return allCases.filter(known.contains)
    }
}

/// The journal of a civil day: the evening's tags and a short free note. `day` is the day of the evening (local midnight):
/// last night's tags weigh on this morning's score, the following day.
public struct JournalEntry: Sendable, Equatable, Codable, Identifiable {
    /// The note is truncated to this length when saved: a word about the day, not a diary.
    public static let noteLimit = 280

    public var id: UUID
    public var day: Date
    public var tags: [JournalTag]
    public var note: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), day: Date, tags: [JournalTag] = [], note: String? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.day = day
        self.tags = JournalTag.ordered(tags.map(\.rawValue))
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// True with no tag and no note: nothing to keep.
    public var isEmpty: Bool {
        tags.isEmpty && (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    /// The note trimmed of surrounding spaces, cut to `noteLimit` characters; `nil` if it is empty.
    public static func cleanedNote(_ note: String?) -> String? {
        guard let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(noteLimit))
    }
}
