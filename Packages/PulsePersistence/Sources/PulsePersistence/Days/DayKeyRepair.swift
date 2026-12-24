import Foundation
import SwiftData

/// Fills in the civil day key on rows that have none and removes duplicates for the same day, the most recent one winning; only
/// for safe days (a recorded key or exact midnight of `calendar`), never on a guess.
/// Extra scores, check-ins and dated-week rows (V15, per program) are marked deleted (the mark goes to iCloud: the other devices,
/// which apply the same rule, keep the same row); extra local readings are deleted for good. No « déjà fait » flag: run each
/// time the store opens, it does nothing when all is in order, and catches rows that arrived from iCloud from a device left on an
/// older version.
enum DayKeyRepair {
    /// Returns true if something changed (and was saved).
    @discardableResult
    static func run(in context: ModelContext, calendar: Calendar, now: Date) throws -> Bool {
        let recoveries = try context.fetch(FetchDescriptor<StoredDailyRecovery>(predicate: #Predicate { $0.deletedAt == nil }))
        for duplicate in repair(recoveries, calendar: calendar) {
            duplicate.deletedAt = now
            duplicate.updatedAt = now
        }
        let checkIns = try context.fetch(FetchDescriptor<StoredCheckIn>(predicate: #Predicate { $0.deletedAt == nil }))
        for duplicate in repair(checkIns, calendar: calendar) {
            duplicate.deletedAt = now
            duplicate.updatedAt = now
        }
        let scheduled = try context.fetch(FetchDescriptor<StoredScheduledDay>(predicate: #Predicate { $0.deletedAt == nil }))
        for duplicate in ScheduledDayRows.repair(scheduled, calendar: calendar) {
            duplicate.deletedAt = now
            duplicate.updatedAt = now
        }
        let readings = try context.fetch(FetchDescriptor<StoredRecoveryReading>())
        for duplicate in repair(readings, calendar: calendar) {
            context.delete(duplicate)
        }
        guard context.hasChanges else { return false }
        try context.save()
        return true
    }

    /// Gives a key to the rows that have none and returns the duplicates to remove. A row whose day is only a guess (written at
    /// midnight in another time zone) is left alone: it keeps a nil key, read back by guessing, until a device in its time zone
    /// repairs it.
    private static func repair<Row: DayKeyedRow>(_ rows: [Row], calendar: Calendar) -> [Row] {
        var duplicates: [Row] = []
        for (key, group) in DayRows.byDay(rows, calendar: calendar, guesses: false) {
            for row in group where row.dayKey == nil {
                row.dayKey = key
            }
            duplicates += group.dropFirst()
        }
        return duplicates
    }
}
