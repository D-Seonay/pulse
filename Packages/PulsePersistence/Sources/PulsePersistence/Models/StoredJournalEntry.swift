import Foundation
import PulseDomain
import SwiftData

/// Le journal d'un jour civil (V10), synchronisé. Les tags sont gardés en texte brut (JSON) : une valeur inconnue, écrite par
/// une version plus récente, est ignorée à la lecture.
@Model
public final class StoredJournalEntry {
    public var id: UUID = UUID()
    public var day: Date = Date()
    /// Le jour civil, « 2026-11-27 », toujours rempli à l'écriture ; optionnel pour suivre `StoredCheckIn.dayKey`.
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
