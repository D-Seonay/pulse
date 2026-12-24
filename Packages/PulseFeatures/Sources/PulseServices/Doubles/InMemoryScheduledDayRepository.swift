import Foundation
import PulseDomain

/// The dated week in memory, by civil day like the SwiftData repository (#210): each row keeps the key of its day
/// (« 2026-11-27 ») and that of the origin day of a move, read in `calendar` when saved. `days(from:to:)` reads them back at
/// midnight of `calendar`: after `travel(to:)`, a session that was placed, moved or completed stays on its day. Only one row
/// per day and per program: the one that holds its day over a rule row, otherwise the last one saved.
public actor InMemoryScheduledDayRepository: ScheduledDayRepository {
    private struct Row {
        var day: ScheduledDay
        var dayKey: String
        var movedFromDayKey: String?
        /// The save order: the most recent row of a day wins.
        var sequence: Int
    }

    private var stored: [UUID: Row] = [:]
    private var calendar: Calendar
    private var sequence = 0

    public init(_ days: [ScheduledDay] = [], calendar: Calendar) {
        self.calendar = calendar
        var rows: [UUID: Row] = [:]
        for (index, day) in days.enumerated() {
            rows[day.id] = Self.row(day, calendar: calendar, sequence: index)
        }
        stored = rows
        sequence = days.count
    }

    /// The device changes time zone (or calendar): the rows keep their civil day.
    public func travel(to calendar: Calendar) {
        self.calendar = calendar
    }

    /// The rows whose civil day, at midnight of `calendar`, falls in `[from, to)`, by day then by creation.
    public func days(from: Date, to: Date) async throws -> [ScheduledDay] {
        var latest: [String: Row] = [:]
        for row in stored.values {
            let slot = "\(row.dayKey)|\(row.day.programID?.uuidString ?? "")"
            if let current = latest[slot], Self.precedes(current, row) { continue }
            latest[slot] = row
        }
        return latest.values.compactMap { row -> ScheduledDay? in
            guard let date = CivilDay.date(for: row.dayKey, calendar: calendar), date >= from, date < to else { return nil }
            var day = row.day
            day.date = date
            day.movedFromDate = row.movedFromDayKey.flatMap { CivilDay.date(for: $0, calendar: calendar) }
            return day
        }
        .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
    }

    /// Saves the row on its civil day; the other rows of that day and that program that it wins over are removed, like the
    /// deletion marker of the SwiftData repository. `updatedAt` stays the caller's, so that tests compare it to their clock.
    public func save(_ day: ScheduledDay) async throws {
        sequence += 1
        let row = Self.row(day, calendar: calendar, sequence: sequence)
        for (id, other) in stored where id != day.id && other.dayKey == row.dayKey && other.day.programID == day.programID
            && Self.precedes(row, other) {
            stored[id] = nil
        }
        stored[day.id] = row
    }

    public func delete(id: UUID) async throws {
        stored[id] = nil
    }

    /// True when `first` wins over `second`: it holds its day (`holdsItsDay`) and the other does not; then the one that
    /// records what happened (`settlesItsDay`, #291); otherwise the last one saved.
    private static func precedes(_ first: Row, _ second: Row) -> Bool {
        let (holds, otherHolds) = (first.day.holdsItsDay, second.day.holdsItsDay)
        if holds != otherHolds { return holds }
        let (settles, otherSettles) = (first.day.settlesItsDay, second.day.settlesItsDay)
        return settles != otherSettles ? settles : first.sequence > second.sequence
    }

    private static func row(_ day: ScheduledDay, calendar: Calendar, sequence: Int) -> Row {
        Row(day: day, dayKey: CivilDay.key(for: day.date, calendar: calendar),
            movedFromDayKey: day.movedFromDate.map { CivilDay.key(for: $0, calendar: calendar) }, sequence: sequence)
    }
}
