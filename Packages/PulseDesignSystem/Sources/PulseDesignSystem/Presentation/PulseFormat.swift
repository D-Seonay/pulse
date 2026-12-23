import Foundation
import PulseDomain

/// Number and duration formats of the mockup. The minus sign is U+2212, spaces are ordinary. Numbers follow the app
/// locale (`PulseLocale`): decimal comma and thin space in French, point and thousands comma in English.
public enum PulseFormat {
    private static let minus = "\u{2212}"
    /// The em dash « — » of a missing value: the same everywhere, gauges, widgets and check-in.
    public static let dash = "\u{2014}"
    /// Beyond this, converting to `Int` makes no sense for a display.
    private static let displayLimit = 1e15

    /// « 5 h 10 », « 7 h 05 », « 8 h », « 45 min ».
    public static func duration(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 {
            return String(localized: "\(rest) min", bundle: .module)
        }
        if rest == 0 {
            return String(localized: "\(hours) h", bundle: .module)
        }
        let padded = rest < 10 ? "0\(rest)" : "\(rest)"
        return String(localized: "\(hours) h \(padded)", bundle: .module)
    }

    /// « 45 s », « 2 min », « 2 min 45 », « 1 min 05 ».
    public static func restDuration(seconds: Int) -> String {
        let minutes = seconds / 60
        let rest = seconds % 60
        if minutes == 0 {
            return String(localized: "\(rest) s", bundle: .module)
        }
        if rest == 0 {
            return String(localized: "\(minutes) min", bundle: .module)
        }
        let padded = rest < 10 ? "0\(rest)" : "\(rest)"
        return String(localized: "\(minutes) min \(padded)", bundle: .module)
    }

    /// « 1,12 », « 7,5 », « 8 »: decimal comma, no superfluous decimal, no thousands separator; « 7.5 » in
    /// English. A non-finite value gives « — ».
    public static func decimal(_ value: Double, maxFractionDigits: Int, locale: Locale = PulseLocale.current) -> String {
        formatted(value, maxFractionDigits: maxFractionDigits, grouping: .never, locale: locale)
    }

    /// « 12 450 », « 62,5 »: decimal comma and non-breaking thin space between thousands (`fr_FR`), no superfluous
    /// decimal; « 12,450 », « 62.5 » in English (`en_US`). A non-finite value gives « — ».
    public static func grouped(_ value: Double, maxFractionDigits: Int, locale: Locale = PulseLocale.current) -> String {
        formatted(value, maxFractionDigits: maxFractionDigits, grouping: .automatic, locale: locale)
    }

    private static func formatted(
        _ value: Double, maxFractionDigits: Int, grouping: NumberFormatStyleConfiguration.Grouping, locale: Locale
    ) -> String {
        guard value.isFinite else { return dash }
        let style = FloatingPointFormatStyle<Double>.number
            .locale(locale)
            .precision(.fractionLength(0...max(0, maxFractionDigits)))
            .grouping(grouping)
        return value.formatted(style)
    }

    /// « +3 % », « −18 % », « 0 % »; « +3% » in English.
    public static func signedPercent(_ value: Double) -> String {
        guard let number = signed(value) else { return dash }
        return percent(number)
    }

    /// « 42 % » in French, « 42% » in English, from an already written number.
    public static func percent(_ number: String) -> String {
        String(localized: "\(number) %", bundle: .module, comment: "Pourcentage : espace avant % en français, aucune en anglais")
    }

    /// « +5 bpm », « −3 bpm », « 0 bpm ».
    public static func signedInteger(_ value: Double, unit: String) -> String {
        guard let number = signed(value) else { return dash }
        return "\(number) \(unit)"
    }

    /// « 44 ms », or « 44 » without a unit. A non-finite value gives « — », without a unit.
    public static func integer(_ value: Double, unit: String?) -> String {
        guard let rounded = roundedForDisplay(value) else { return dash }
        let number = "\(rounded)"
        guard let unit else { return number }
        return "\(number) \(unit)"
    }

    /// A non-finite or out-of-range value is not shown: never a crash in a formatter.
    private static func roundedForDisplay(_ value: Double) -> Int? {
        guard value.isFinite, abs(value) < displayLimit else { return nil }
        return Int(value.rounded())
    }

    private static func signed(_ value: Double) -> String? {
        guard let rounded = roundedForDisplay(value) else { return nil }
        if rounded > 0 { return "+\(rounded)" }
        if rounded < 0 { return "\(minus)\(-rounded)" }
        return "0"
    }
}
