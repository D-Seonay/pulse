import Foundation
import PulseDomain
import SwiftData

/// The dated week: one row per civil day (« 2026-11-27 ») and per program. The day is read in `calendar`; a row written in
/// another time zone (travel, another device) is found by its key and read back at midnight of `calendar`, just like the
/// origin day of a move. Duplicates of the same day (two offline devices) are read back as a single row: the one that holds
/// its day ahead of a rule row, otherwise the most recent (`ScheduledDayRows`); the next `save` of the authoritative row
/// marks the others deleted.
public actor SwiftDataScheduledDayRepository: ModelActor, ScheduledDayRepository {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor
    private let calendar: Calendar

    public init(modelContainer: ModelContainer, calendar: Calendar) {
        self.modelContainer = modelContainer
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.calendar = calendar
    }

    /// The rows whose civil day, at midnight of `calendar`, falls in `[from, to)`, by day then by creation.
    public func days(from: Date, to: Date) throws -> [ScheduledDay] {
        let wide = DayKey.widened(from: from, to: to)
        let (lower, upper) = (wide.from, wide.to)
        let rows = try modelContext.fetch(FetchDescriptor<StoredScheduledDay>(
            predicate: #Predicate { $0.deletedAt == nil && $0.date >= lower && $0.date < upper }))
        return ScheduledDayRows.byDay(rows, calendar: calendar)
            .compactMap { key, group in group.first?.toDomain(key: key, calendar: calendar) }
            .filter { $0.date >= from && $0.date < to }
            .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
    }

    public func save(_ day: ScheduledDay) throws {
        var stamped = day
        stamped.updatedAt = Date()
        let id = day.id
        if let existing = try modelContext.first(StoredScheduledDay.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            existing.write(stamped, calendar: calendar, isNew: false)
            try markDuplicatesDeleted(of: existing, at: stamped.updatedAt)
        } else {
            let row = StoredScheduledDay(stamped)
            row.write(stamped, calendar: calendar, isNew: true)
            modelContext.insert(row)
            try markDuplicatesDeleted(of: row, at: stamped.updatedAt)
        }
        try modelContext.saveOrRollback()
    }

    public func delete(id: UUID) throws {
        guard let stored = try modelContext.first(StoredScheduledDay.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) else {
            return
        }
        stored.deletedAt = Date()
        try modelContext.saveOrRollback()
    }

    /// Marks deleted the other rows of the civil day and program of `row` that it takes precedence over
    /// (`ScheduledDayRows.precedes`); the mark goes to iCloud. A row that holds its day stays when `row` is a rule row.
    /// Without the rows whose day is only estimated, and nothing if the day of `row` is.
    private func markDuplicatesDeleted(of row: StoredScheduledDay, at date: Date) throws {
        guard let key = row.dayKey else { return }
        let wide = DayKey.widened(from: row.date, to: row.date)
        let (lower, upper) = (wide.from, wide.to)
        let programID = row.programID
        let candidates = try modelContext.fetch(FetchDescriptor<StoredScheduledDay>(
            predicate: #Predicate { $0.deletedAt == nil && $0.programID == programID && $0.date >= lower && $0.date < upper }))
        let sameDay = DayRows.byDay(candidates, calendar: calendar, guesses: false)[key] ?? []
        for other in sameDay where other.id != row.id && ScheduledDayRows.precedes(row, other) {
            other.deletedAt = date
            other.updatedAt = date
        }
    }
}
