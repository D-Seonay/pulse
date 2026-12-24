import Foundation
import PulseDomain
import SwiftData

/// The journal of a civil day (V10), synced. The tags are kept as raw text (JSON): an unknown value, written by
/// a newer version, is ignored when read.
@Model
public final class StoredJournalEntry {
    public var id: UUID = UUID()
    public var day: Date = Date()
    /// The civil day, « 2026-11-27 », always filled in on write; optional to follow `StoredCheckIn.dayKey`.
    public var dayKey: String?
    public var tags: Data?
    public var note: String?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ entry: JournalEntry) {
        id = entry.id
        createdAt = entry.createdAt
        apply(entry)
    }

    public func apply(_ entry: JournalEntry) {
        day = entry.day
        tags = CodableColumn.encode(entry.tags.map(\.rawValue))
        note = JournalEntry.cleanedNote(entry.note)
        updatedAt = entry.updatedAt
    }

    public func toDomain() -> JournalEntry {
        JournalEntry(id: id, day: day, tags: JournalTag.ordered(CodableColumn.decode([String].self, from: tags, default: [])),
                     note: note, createdAt: createdAt, updatedAt: updatedAt)
    }
}
