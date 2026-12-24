import Foundation
import PulseDomain

extension StoredScheduledDay: DayKeyedRow {
    var day: Date { date }
    var tieBreaker: String { id.uuidString }
}

/// The dated week by civil day (V15): one row per day and per program. Two devices, or a trip, can leave several. A row that
/// holds its day (`ScheduledDay.holdsItsDay`: set by the user, validated by hand or linked to a completed session) comes before
/// a rule row, otherwise a swap made offline would lose its day to a rule written after it on another device; then the most
/// recent one is authoritative, as for scores (`DayRows`).
enum ScheduledDayRows {
    /// The rows by program and civil day, the authoritative one first. `guesses` false: without the rows whose day is only a
    /// guess, to record a key or remove a duplicate without getting the day wrong.
    static func byDay(_ rows: [StoredScheduledDay], calendar: Calendar, guesses: Bool = true)
        -> [(key: String, rows: [StoredScheduledDay])] {
        Dictionary(grouping: rows, by: \.programID).values.flatMap { sameProgram in
            DayRows.byDay(sameProgram, calendar: calendar, guesses: guesses).map { key, group in
                (key: key, rows: group.count > 1 ? group.sorted(by: precedes) : group)
            }
        }
    }

    /// True when `first` is authoritative over `second`: it holds its day and the other does not; otherwise the most recent
    /// (`updatedAt`, then the identifier, the same order on every device). Two rows that both hold their day: the one that records what
    /// happened (`ScheduledDay.settlesItsDay`) wins before recency (#291).
    static func precedes(_ first: StoredScheduledDay, _ second: StoredScheduledDay) -> Bool {
        let (day, other) = (first.toDomain(), second.toDomain())
        if day.holdsItsDay != other.holdsItsDay { return day.holdsItsDay }
        if day.settlesItsDay != other.settlesItsDay { return day.settlesItsDay }
        return (first.updatedAt, first.tieBreaker) > (second.updatedAt, second.tieBreaker)
    }

    /// Gives keys to the rows that have none and returns the duplicates to remove. A row whose day is only a guess (written at
    /// midnight in another time zone) is left alone; the original day of a move follows the same rule, and only gets its key if it
    /// is a midnight of `calendar`.
    static func repair(_ rows: [StoredScheduledDay], calendar: Calendar) -> [StoredScheduledDay] {
        var duplicates: [StoredScheduledDay] = []
        for (key, group) in byDay(rows, calendar: calendar, guesses: false) {
            for row in group where row.dayKey == nil {
                row.dayKey = key
            }
            duplicates += group.dropFirst()
        }
        for row in rows where row.movedFromDayKey == nil {
            guard let origin = row.movedFromDate, let key = DayKey.exact(nil, day: origin, calendar: calendar) else { continue }
            row.movedFromDayKey = key
        }
        return duplicates
    }
}

extension StoredScheduledDay {
    /// The row read back for `calendar`: `date` at midnight of its civil day `key`, and the origin of a move at midnight of its own.
    func toDomain(key: String, calendar: Calendar) -> ScheduledDay? {
        guard let date = DayKey.date(for: key, calendar: calendar) else { return nil }
        var day = toDomain()
        day.date = date
        if let origin = movedFromDate {
            let originKey = DayKey.effective(movedFromDayKey, day: origin, calendar: calendar)
            day.movedFromDate = DayKey.date(for: originKey, calendar: calendar) ?? origin
        }
        return day
    }

    /// Copies `day` and sets the keys of its day and of the original day, read in `calendar`. On an already stored row (`isNew`
    /// false), a day that was only a guess when read, and that `day` did not change, keeps its date and its nil key: a guess is
    /// not saved.
    func write(_ day: ScheduledDay, calendar: Calendar, isNew: Bool) {
        let previous = isNew ? nil : (date: date, key: dayKey, origin: movedFromDate, originKey: movedFromDayKey)
        apply(day)
        (date, dayKey) = Self.stored(day.date, replacing: previous.map { ($0.date, $0.key) }, calendar: calendar)
        if let origin = day.movedFromDate {
            let was = previous.flatMap { row in row.origin.map { ($0, row.originKey) } }
            (movedFromDate, movedFromDayKey) = Self.stored(origin, replacing: was, calendar: calendar)
        } else {
            (movedFromDate, movedFromDayKey) = (nil, nil)
        }
    }

    /// The day to store for `date`: midnight of its civil day and its key; or the old value, without a key, when it already
    /// designated this day by guess.
    private static func stored(_ date: Date, replacing previous: (date: Date, key: String?)?, calendar: Calendar) -> (Date, String?) {
        let key = DayKey.key(for: date, calendar: calendar)
        if let previous, previous.key == nil, DayKey.exact(nil, day: previous.date, calendar: calendar) == nil,
           DayKey.effective(nil, day: previous.date, calendar: calendar) == key {
            return (previous.date, nil)
        }
        return (DayKey.date(for: key, calendar: calendar) ?? calendar.startOfDay(for: date), key)
    }
}
