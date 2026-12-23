import Foundation
import PulseDomain
import SwiftData

/// The journal: one entry per civil day, like the check-ins (`SwiftDataRecoveryRepository`). Two offline devices may write
/// the same day: the most recent is read, and the next `save` of the day marks the others deleted.
public actor SwiftDataJournalRepository: ModelActor, JournalRepository {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor
    private let calendar: Calendar

    public init(modelContainer: ModelContainer, calendar: Calendar) {
        self.modelContainer = modelContainer
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.calendar = calendar
    }

    public func entries(from: Date, to: Date) throws -> [JournalEntry] {
        let wide = DayKey.widened(from: from, to: to)
        let (lower, upper) = (wide.from, wide.to)
        let rows = try modelContext.fetch(FetchDescriptor<StoredJournalEntry>(
            predicate: #Predicate { $0.deletedAt == nil && $0.day >= lower && $0.day < upper }))
        return DayRows.byDay(rows, calendar: calendar).compactMap { key, group -> (String, JournalEntry)? in
            guard let row = group.first, let day = DayKey.date(for: key, calendar: calendar), day >= from, day < to else { return nil }
            var entry = row.toDomain()
            entry.day = day
            return (key, entry)
        }
        .sorted { $0.0 < $1.0 }
        .map(\.1)
    }

    public func save(_ entry: JournalEntry) throws {
        let key = DayKey.key(for: entry.day, calendar: calendar)
        let day = DayKey.date(for: key, calendar: calendar) ?? calendar.startOfDay(for: entry.day)
        let now = Date()
        let wide = DayKey.widened(from: day, to: day)
        let (lower, upper) = (wide.from, wide.to)
        let candidates = try modelContext.fetch(FetchDescriptor<StoredJournalEntry>(
            predicate: #Predicate { $0.deletedAt == nil && $0.day >= lower && $0.day < upper }))
        let rows = DayRows.byDay(candidates, calendar: calendar, guesses: false)[key] ?? []
        if entry.isEmpty {
            markDeleted(rows, at: now)
        } else {
            var stamped = entry
            stamped.day = day
            stamped.updatedAt = now
            if let existing = rows.first {
                stamped.id = existing.id
                stamped.createdAt = existing.createdAt
                existing.apply(stamped)
                existing.dayKey = key
                markDeleted(rows.dropFirst(), at: now)
            } else {
                let row = StoredJournalEntry(stamped)
                row.dayKey = key
                modelContext.insert(row)
            }
        }
        try modelContext.saveOrRollback()
    }

    private func markDeleted<Rows: Sequence>(_ rows: Rows, at date: Date) where Rows.Element == StoredJournalEntry {
        for row in rows {
            row.deletedAt = date
            row.updatedAt = date
        }
    }
}
