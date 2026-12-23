import Foundation
import PulseDomain

/// The habitual wake time: the median of the wake times of the last 14 nights, weekdays and weekends apart. Pure, and never
/// stored: recomputed from the local Apple Health cache, it never leaves the iPhone (M8 boundary). A night is attached to the day
/// of its wake-up, before noon: no need for the clock that starts at noon, minutes after midnight are enough.
public enum HabitualWake {
    /// Under this number of nights, a group (weekday or weekend) takes the median of all nights.
    public static let groupMinimumNights = 3
    /// Under this number of nights in total, no habitual time.
    public static let minimumNights = 5
    private static let roundingMinutes = 5

    /// The median, rounded to 5 minutes, of the wake times of the requested group (weekend: Saturday and Sunday, by wake-up day); a
    /// group of fewer than `groupMinimumNights` nights takes the median of all nights, which needs `minimumNights`; otherwise `nil`.
    public static func minutes(wokeUp: [Date], weekend: Bool, calendar: Calendar) -> Int? {
        let all = wokeUp.map { (date: $0, minutes: clockMinutes($0, calendar: calendar)) }
        let group = all.filter { isWeekend($0.date, calendar: calendar) == weekend }.map(\.minutes)
        if group.count >= groupMinimumNights { return median(group) }
        guard all.count >= minimumNights else { return nil }
        return median(all.map(\.minutes))
    }

    private static func isWeekend(_ date: Date, calendar: Calendar) -> Bool {
        let weekday = Weekday(date: date, calendar: calendar)
        return weekday == .saturday || weekday == .sunday
    }

    private static func clockMinutes(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2
            : Double(sorted[middle])
        return Int((median / Double(roundingMinutes)).rounded()) * roundingMinutes
    }
}
