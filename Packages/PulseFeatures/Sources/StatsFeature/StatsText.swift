import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The French formats of the five Stats views: `PulseFormat` for numbers and durations, plus race times.
enum StatsText {
    /// A value that cannot be displayed (not finite, negative) gives « — », like `PulseFormat`.
    static let dash = "\u{2014}"

    /// « 2 140 », « 91 200 »: thousands separated by a narrow no-break space, no decimals (like `PlanningText.tonnage`).
    static func number(_ value: Double) -> String {
        guard value.isFinite else { return dash }
        return value.formatted(.number.precision(.fractionLength(0)).locale(PulseLocale.current))
    }

    /// « +6 % », « −4 % »; `nil` with no previous period to compare.
    static func change(_ comparison: StatsComparison?) -> String? {
        comparison?.change.map { PulseFormat.signedPercent($0 * 100) }
    }

    /// « 7 h 12 », « 45 min »: minutes, rounded.
    static func duration(minutes: Double) -> String {
        guard minutes.isFinite, minutes >= 0, minutes < 1e12 else { return dash }
        return PulseFormat.duration(minutes: Int(minutes.rounded()))
    }

    /// « 24:31 », « 1:45:07 »: a race time.
    static func raceTime(seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < 1e12 else { return dash }
        let total = Int(seconds.rounded())
        let hours = total / 3_600
        let minutes = total % 3_600 / 60
        let rest = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%d:%02d", minutes, rest)
    }

    /// « 24 novembre » (`month: .wide`) or « 24 nov. » (`.abbreviated`), in the calendar's time zone.
    static func dayMonth(_ date: Date, calendar: Calendar, month: Date.FormatStyle.Symbol.Month = .wide) -> String {
        var style = Date.FormatStyle.dateTime.day().month(month)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// « 28 oct. », or « 28 oct. 2025 » outside the year of `today`: the date of a record or of a first session.
    static func shortDate(_ date: Date, calendar: Calendar, today: Date) -> String {
        guard calendar.component(.year, from: date) != calendar.component(.year, from: today) else {
            return dayMonth(date, calendar: calendar, month: .abbreviated)
        }
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).year()
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// « 64,3 km ».
    static func kilometers(meters: Double) -> String {
        guard meters.isFinite, meters >= 0 else { return dash }
        let units = PulseUnits.current
        let distance = units.displayedDistance(meters: meters)
            .formatted(.number.precision(.fractionLength(1)).locale(PulseLocale.current))
        return "\(distance) \(units.distanceSymbol)"
    }
}
