import Foundation

/// Bedtime regularity: the mean deviation of fall-asleep times from their median. Pure, and never stored (M8 boundary).
public enum BedtimeRegularity {
    public static let windowNights = 14
    public static let minimumNights = 5
    private static let roundingMinutes = 5

    public enum Level: Sendable, Equatable {
        case regular, fairlyRegular, irregular
    }

    /// The mean deviation from the median, in minutes rounded to 5, on a clock that starts at noon (23:30 and 00:30 are one hour apart,
    /// not 23 hours); `nil` under `minimumNights` nights.
    public static func minutes(fellAsleep: [Date], calendar: Calendar) -> Int? {
        guard fellAsleep.count >= minimumNights else { return nil }
        let times = fellAsleep.map { HabitualBedtime.dialMinutes($0, calendar: calendar) }.sorted()
        let middle = times.count / 2
        let median = times.count.isMultiple(of: 2)
            ? Double(times[middle - 1] + times[middle]) / 2
            : Double(times[middle])
        let meanGap = times.reduce(0.0) { $0 + abs(Double($1) - median) } / Double(times.count)
        return Int((meanGap / Double(roundingMinutes)).rounded()) * roundingMinutes
    }

    /// Regular up to 30 min of deviation, fairly regular up to 60, irregular beyond.
    public static func level(minutes: Int) -> Level {
        if minutes <= 30 { return .regular }
        return minutes <= 60 ? .fairlyRegular : .irregular
    }
}
