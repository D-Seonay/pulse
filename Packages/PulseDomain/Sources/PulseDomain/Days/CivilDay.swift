import Foundation

/// The civil key of a day, « 2026-11-27 »: the same in Paris and in New York, unlike local midnight. Repositories use it to find
/// the « une par jour » rows (scores, check-ins, journal, dated week), whatever the time zone that wrote them.
public enum CivilDay {
    /// « 2026-11-27 » for `date` read in the time zone of `calendar`, always in Gregorian: an iPhone set to the Buddhist calendar
    /// (Settings > Calendar) writes the same key as a Gregorian iPad.
    public static func key(for date: Date, calendar: Calendar) -> String {
        let gregorian = gregorian(in: calendar)
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Midnight of this civil day (Gregorian) in the time zone of `calendar`; `nil` for an unreadable key.
    public static func date(for key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let gregorian = gregorian(in: calendar)
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        return gregorian.date(from: components).map { gregorian.startOfDay(for: $0) }
    }

    /// The Gregorian calendar of the time zone of `calendar`, in which all keys are written and read.
    private static func gregorian(in calendar: Calendar) -> Calendar {
        if calendar.identifier == .gregorian { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        gregorian.locale = Locale(identifier: "en_US_POSIX")
        return gregorian
    }
}
