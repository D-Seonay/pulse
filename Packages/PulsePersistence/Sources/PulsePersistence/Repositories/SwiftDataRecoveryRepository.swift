import Foundation
import PulseDomain
import SwiftData

/// Scores and check-ins: one record per civil day (« 2026-11-27 »), replaced on each `save`. The day is read in `calendar`; a
/// row written in another time zone (travel, another device) is found by its key and read back at midnight of `calendar`.
/// Duplicates of the same day (two offline devices) are read back as a single row, the most recent, and the next `save` of
/// the day marks the others deleted.
public actor SwiftDataRecoveryRepository: ModelActor, RecoveryRepository {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor
    private let calendar: Calendar

    public init(modelContainer: ModelContainer, calendar: Calendar) {
        self.modelContainer = modelContainer
        modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.calendar = calendar
    }

    public func dailyRecoveries(from: Date, to: Date) throws -> [DailyRecovery] {
        let wide = DayKey.widened(from: from, to: to)
        let (lower, upper) = (wide.from, wide.to)
        let rows = try modelContext.fetch(FetchDescriptor<StoredDailyRecovery>(
            predicate: #Predicate { $0.deletedAt == nil && $0.day >= lower && $0.day < upper }))
        let recoveries = latest(rows, from: from, to: to) { row, day in
            var recovery = row.toDomain()
            recovery.day = day
            return recovery
        }
        let readings = try modelContext.fetch(FetchDescriptor<StoredRecoveryReading>(
            predicate: #Predicate { $0.day >= lower && $0.day < upper }))
        return RecoveryReadingJoin.fill(recoveries, with: readings, calendar: calendar)
    }

    /// The score goes to the synced store, the raw Apple Health values to the local store, in a single `save()`.
    /// An old synced row loses its raw values: those of `recovery` are authoritative and go to the local reading.
    public func save(_ recovery: DailyRecovery) throws {
        let (key, day) = normalized(recovery.day)
        var stamped = recovery
        stamped.day = day
        stamped.updatedAt = Date()
        let rows = try sameDay(StoredDailyRecovery.self, key: key, day: day) { lower, upper in
            #Predicate { $0.deletedAt == nil && $0.day >= lower && $0.day < upper }
        }
        if let existing = rows.first {
            stamped.id = existing.id
            stamped.createdAt = existing.createdAt
            existing.apply(stamped)
            existing.dayKey = key
            existing.clearHealthValues()
            markDeleted(rows.dropFirst(), at: stamped.updatedAt)
        } else {
            let row = StoredDailyRecovery(stamped)
            row.dayKey = key
            modelContext.insert(row)
        }
        try writeReading(of: stamped, key: key)
        try modelContext.saveOrRollback()
    }

    /// Creates, updates or deletes the day's local reading, depending on whether raw values remain; deletes duplicate readings
    /// of the same day.
    private func writeReading(of recovery: DailyRecovery, key: String) throws {
        let now = recovery.updatedAt
        let rows = try sameDay(StoredRecoveryReading.self, key: key, day: recovery.day) { lower, upper in
            #Predicate { $0.day >= lower && $0.day < upper }
        }
        for duplicate in rows.dropFirst() {
            modelContext.delete(duplicate)
        }
        if let existing = rows.first {
            existing.apply(recovery, at: now)
            existing.dayKey = key
            if existing.isEmpty { modelContext.delete(existing) }
        } else {
            let reading = StoredRecoveryReading(day: recovery.day, dayKey: key, from: recovery, at: now)
            if !reading.isEmpty { modelContext.insert(reading) }
        }
    }

    /// Only touches the local readings: the synced row (and its `updatedAt`) stays as it is. A single SwiftData read for the
    /// whole range of nights with stages (readings that already have stages stay in the database), then a single `save()`.
    public func backfillSleepStages(_ nights: [NightSample]) throws {
        var sleepByDay: [String: SleepSummary] = [:]
        var days: [Date] = []
        for night in nights {
            guard let sleep = night.sleep, sleep.coreMinutes != nil else { continue }
            sleepByDay[DayKey.key(for: night.day, calendar: calendar)] = sleep
            days.append(night.day)
        }
        guard let first = days.min(), let last = days.max(),
              let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) else { return }
        let wide = DayKey.widened(from: calendar.startOfDay(for: first), to: end)
        let (lower, upper) = (wide.from, wide.to)
        let readings = try modelContext.fetch(FetchDescriptor<StoredRecoveryReading>(
            predicate: #Predicate { $0.day >= lower && $0.day < upper && $0.coreMinutes == nil }))
        var changed = false
        for reading in readings {
            guard let sleep = sleepByDay[DayKey.effective(reading.dayKey, day: reading.day, calendar: calendar)],
                  reading.asleepMinutes == sleep.asleepMinutes, reading.deepMinutes == sleep.deepMinutes else { continue }
            reading.coreMinutes = sleep.coreMinutes
            reading.remMinutes = sleep.remMinutes
            reading.unspecifiedMinutes = sleep.unspecifiedMinutes
            reading.awakeMinutes = sleep.awakeMinutes
            changed = true
        }
        if changed { try modelContext.saveOrRollback() }
    }

    public func checkIns(from: Date, to: Date) throws -> [CheckIn] {
        let wide = DayKey.widened(from: from, to: to)
        let (lower, upper) = (wide.from, wide.to)
        let rows = try modelContext.fetch(FetchDescriptor<StoredCheckIn>(
            predicate: #Predicate { $0.deletedAt == nil && $0.day >= lower && $0.day < upper }))
        return latest(rows, from: from, to: to) { row, day in
            var checkIn = row.toDomain()
            checkIn.day = day
            return checkIn
        }.map(\.recovery)
    }

    public func save(_ checkIn: CheckIn) throws {
        let (key, day) = normalized(checkIn.day)
        var stamped = checkIn
        stamped.day = day
        stamped.updatedAt = Date()
        let rows = try sameDay(StoredCheckIn.self, key: key, day: day) { lower, upper in
            #Predicate { $0.deletedAt == nil && $0.day >= lower && $0.day < upper }
        }
        if let existing = rows.first {
            stamped.id = existing.id
            stamped.createdAt = existing.createdAt
            existing.apply(stamped)
            existing.dayKey = key
            markDeleted(rows.dropFirst(), at: stamped.updatedAt)
        } else {
            let row = StoredCheckIn(stamped)
            row.dayKey = key
            modelContext.insert(row)
        }
        try modelContext.saveOrRollback()
    }

    // MARK: Civil days

    /// The civil key of `date` and midnight of that day in `calendar`.
    private func normalized(_ date: Date) -> (key: String, day: Date) {
        let key = DayKey.key(for: date, calendar: calendar)
        return (key, DayKey.date(for: key, calendar: calendar) ?? calendar.startOfDay(for: date))
    }

    /// The rows of civil day `key`, most recent first, read in a window wide enough for all time zones. Without the rows from
    /// before V9 whose day is only estimated: they are neither rewritten nor marked deleted.
    private func sameDay<Row: PersistentModel & DayKeyedRow>(
        _ type: Row.Type, key: String, day: Date, predicate: (Date, Date) -> Predicate<Row>
    ) throws -> [Row] {
        let wide = DayKey.widened(from: day, to: day)
        let rows = try modelContext.fetch(FetchDescriptor<Row>(predicate: predicate(wide.from, wide.to)))
        return DayRows.byDay(rows, calendar: calendar, guesses: false)[key] ?? []
    }

    /// The most recent row of each civil day whose midnight, in `calendar`, falls in `[from, to)`, sorted by day (a key
    /// « 2026-11-27 » sorts like its date).
    private func latest<Row: DayKeyedRow, Value>(
        _ rows: [Row], from: Date, to: Date, _ transform: (Row, Date) -> Value
    ) -> [(key: String, recovery: Value)] {
        DayRows.byDay(rows, calendar: calendar).compactMap { key, group -> (key: String, recovery: Value)? in
            guard let row = group.first, let day = DayKey.date(for: key, calendar: calendar), day >= from, day < to else {
                return nil
            }
            return (key, transform(row, day))
        }
        .sorted { $0.key < $1.key }
    }

    /// Marks the duplicates of a day deleted; the mark goes to iCloud.
    private func markDeleted<Rows: Sequence>(_ rows: Rows, at date: Date) where Rows.Element: StoredSoftDeletable {
        for row in rows {
            row.deletedAt = date
            row.updatedAt = date
        }
    }
}

/// A synced row that is deleted by marking it.
protocol StoredSoftDeletable: AnyObject {
    var deletedAt: Date? { get set }
    var updatedAt: Date { get set }
}

extension StoredDailyRecovery: StoredSoftDeletable {}
extension StoredCheckIn: StoredSoftDeletable {}
