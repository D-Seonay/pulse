import Foundation

/// A « une par jour civil » row: score, check-in, journal or night reading.
protocol DayKeyedRow: AnyObject {
    var day: Date { get }
    var dayKey: String? { get set }
    var updatedAt: Date { get }
    /// Breaks a tie between two rows written at the same instant, the same way on every device.
    var tieBreaker: String { get }
}

extension StoredDailyRecovery: DayKeyedRow {
    var tieBreaker: String { id.uuidString }
}

extension StoredCheckIn: DayKeyedRow {
    var tieBreaker: String { id.uuidString }
}

extension StoredJournalEntry: DayKeyedRow {
    var tieBreaker: String { id.uuidString }
}

extension StoredRecoveryReading: DayKeyedRow {
    var tieBreaker: String { String(day.timeIntervalSinceReferenceDate) }
}

/// Two devices, or a trip, can leave several rows for the same civil day: the most recent one is authoritative.
enum DayRows {
    /// The rows by civil day, most recent first (`updatedAt`, then `tieBreaker`). `guesses` false: without the rows whose day is
    /// only a guess (`DayKey.exact` nil), to record a key or remove a duplicate without getting the day wrong.
    static func byDay<Row: DayKeyedRow>(_ rows: [Row], calendar: Calendar, guesses: Bool = true) -> [String: [Row]] {
        var groups: [String: [Row]] = [:]
        for row in rows {
            let key = guesses ? DayKey.effective(row.dayKey, day: row.day, calendar: calendar)
                : DayKey.exact(row.dayKey, day: row.day, calendar: calendar)
            guard let key else { continue }
            groups[key, default: []].append(row)
        }
        for (key, group) in groups where group.count > 1 {
            groups[key] = group.sorted { ($0.updatedAt, $0.tieBreaker) > ($1.updatedAt, $1.tieBreaker) }
        }
        return groups
    }

    /// The most recent row of each civil day, sorted by day (a key « 2026-11-27 » sorts like its date).
    static func latest<Row: DayKeyedRow>(_ rows: [Row], calendar: Calendar) -> [(key: String, row: Row)] {
        byDay(rows, calendar: calendar).compactMap { key, group in group.first.map { (key: key, row: $0) } }
            .sorted { $0.key < $1.key }
    }
}
