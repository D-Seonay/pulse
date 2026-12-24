import Foundation
import PulseDomain

/// The civil key of a day, « 2026-11-27 »: the same in Paris and in New York, unlike local midnight. « une par jour »
/// rows (scores, check-ins, night reads, dated week) are found by it; their `day` stays the midnight of the
/// calendar that wrote it.
public enum DayKey {
    /// The largest difference between two time zones (UTC−12 to UTC+14) is 26 h: a 36 h window around local midnight
    /// contains the midnight of any time zone for the same civil day.
    static let window: TimeInterval = 36 * 3_600

    /// « 2026-11-27 » for `date` read in the time zone of `calendar`, always Gregorian (`CivilDay`, shared with the in-memory
    /// fakes of the services).
    public static func key(for date: Date, calendar: Calendar) -> String {
        CivilDay.key(for: date, calendar: calendar)
    }

    /// Midnight of this civil day (Gregorian) in the time zone of `calendar`; `nil` for an unreadable key.
    public static func date(for key: String, calendar: Calendar) -> Date? {
        CivilDay.date(for: key, calendar: calendar)
    }

    /// The stored key; for a row written before V9 (or by an older version of the app, on another device), the one its
    /// `day`, midnight of the time zone that wrote it, designates. Midnight of `calendar`: the day of `calendar`. Otherwise the
    /// row comes from another, unknown time zone: the day whose UTC midnight is nearest, right for any zone from UTC−11 to
    /// UTC+11 (midnight in Paris on the 27th is 18:00 on the 26th in New York: the New York day would be the 26th). This
    /// estimate is wrong beyond that (Auckland in summer, Samoa, Tonga): it is for reading, never to save a key or remove a duplicate.
    static func effective(_ stored: String?, day: Date, calendar: Calendar) -> String {
        exact(stored, day: day, calendar: calendar) ?? key(for: day.addingTimeInterval(12 * 3_600), calendar: utc)
    }

    /// The stored key, or the one of a row written at exactly midnight of `calendar`; `nil` when it would have to be estimated.
    static func exact(_ stored: String?, day: Date, calendar: Calendar) -> String? {
        if let stored { return stored }
        return calendar.startOfDay(for: day) == day ? key(for: day, calendar: calendar) : nil
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// The instants to read to cover the civil days of `[from, to)` whatever the time zone that wrote them.
    static func widened(from: Date, to: Date) -> (from: Date, to: Date) {
        (from.addingTimeInterval(-window), to.addingTimeInterval(window))
    }
}
