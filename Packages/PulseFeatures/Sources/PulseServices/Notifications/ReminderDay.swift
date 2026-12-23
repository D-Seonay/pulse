import Foundation

/// The civil day of a reminder, written « 2026-11-20 » in the notification (#216). Local midnight, written as an absolute
/// instant, changes day with the time zone: a reminder scheduled in Paris for the 20th and tapped in New York dated the
/// intake the 19th. The key is reread in the time zone of the moment: the 20th stays the 20th.
public enum ReminderDay {
    /// « 2026-11-20 » for `day` read in the time zone of `calendar`, always Gregorian.
    public static func key(for day: Date, calendar: Calendar) -> String {
        let parts = gregorian(in: calendar).dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Midnight of that civil day in the time zone of `calendar`; `nil` for an unreadable key.
    public static func day(forKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").map { Int($0) }
        guard parts.count == 3, let year = parts[0], let month = parts[1], let day = parts[2],
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        let gregorian = gregorian(in: calendar)
        return gregorian.date(from: DateComponents(year: year, month: month, day: day)).map { gregorian.startOfDay(for: $0) }
    }

    /// The day of a reminder read from its notification's `userInfo`: the civil key when present, otherwise the absolute
    /// instant of reminders scheduled by an earlier version, still pending at the update.
    public static func day(key: Any?, legacyTimestamp: Any?, calendar: Calendar) -> Date? {
        if let key = key as? String, let day = day(forKey: key, calendar: calendar) { return day }
        return (legacyTimestamp as? TimeInterval).map(Date.init(timeIntervalSince1970:))
    }

    private static func gregorian(in calendar: Calendar) -> Calendar {
        if calendar.identifier == .gregorian { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
}
