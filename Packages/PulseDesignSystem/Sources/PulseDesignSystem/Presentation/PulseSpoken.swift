import Foundation
import PulseDomain

/// The texts read by VoiceOver and by the announcement voice, in the app language, with numbers said naturally: never
/// « kg », « lb », « min », « tiret » or a month abbreviation. Pure functions; every word goes through the string catalog
/// (« 135 pounds », « 5 minutes 29 per mile » in English), and the singular follows the language rule (`PulseLocale`).
public enum PulseSpoken {
    /// « 0 série », « 1 série », « 2 séries »: singular up to 1, plural beyond; in English, singular for 1
    /// only (« 0 sets »). Also used for visible display.
    public static func count(_ n: Int, singular: String, plural: String) -> String {
        let number = PulseFormat.grouped(Double(n), maxFractionDigits: 0)
        let word = PulseLocale.takesSingular(Double(n)) ? singular : plural
        return String(localized: "\(number) \(word)", bundle: .module)
    }

    /// « 80 kilos », « 62,5 kilos », « 1 kilo », « 12 450 kilos »; « 135 livres » when the app is in pounds. The value is in
    /// kilograms and is said in the unit of `units`. The singular applies below 2 in French (for 1 only in English), based on
    /// the rounded value as it is said: 1.996 gives « 2 kilos ».
    public static func kilos(_ kg: Double, units: PulseUnits = .current) -> String {
        displayedWeight(units.displayedWeight(kilograms: kg), units: units)
    }

    /// « 62,5 kilos », « 135 livres »: a value already in the displayed unit (keypad buffer, plate in pounds). Two decimals
    /// at most, to the quarter or the tenth in pounds (1.25 pounds stays « 1,25 »).
    public static func displayedWeight(_ shown: Double, units: PulseUnits = .current) -> String {
        let value = units.snappedWeight(displayed: shown)
        let digits = units.weightFractionDigits(2)
        let number = PulseFormat.grouped(value, maxFractionDigits: digits)
        let scale = pow(10, Double(digits))
        let singular = PulseLocale.takesSingular((value * scale).rounded() / scale)
        switch units.weightUnit {
        case .kg:
            return singular ? String(localized: "\(number) kilo", bundle: .module)
                : String(localized: "\(number) kilos", bundle: .module)
        case .lb:
            return singular ? String(localized: "\(number) livre", bundle: .module)
                : String(localized: "\(number) livres", bundle: .module)
        }
    }

    /// « kilos » or « livres »: the spoken weight unit, in the plural (« Charge en kilos »).
    public static func weightUnitName(units: PulseUnits = .current) -> String {
        units.weightUnit == .kg ? String(localized: "kilos", bundle: .module) : String(localized: "livres", bundle: .module)
    }

    /// « kilomètre » or « mile »: the spoken distance unit, in the singular (« à chaque kilomètre »).
    public static func distanceUnitName(units: PulseUnits = .current) -> String {
        units.distanceUnit == .km ? String(localized: "kilomètre", bundle: .module) : String(localized: "mile", bundle: .module)
    }

    /// « 8,2 kilomètres », « 1,5 kilomètre », « 1 kilomètre »; « 5,1 miles » in a region using miles. The value is in
    /// kilometers. One decimal at most; the singular applies below 2 in French (for 1 only in English), based on the
    /// rounded value as it is said:
    /// 1.96 gives « 2 kilomètres ». Rounding to the nearest even is that of the formatters that display the distance:
    /// 1.45 km is shown « 1,4 km » and said « 1,4 kilomètre ».
    public static func kilometres(_ km: Double, units: PulseUnits = .current) -> String {
        let rounded = (units.displayedDistance(kilometres: km) * 10).rounded(.toNearestOrEven) / 10
        let number = PulseFormat.grouped(rounded, maxFractionDigits: 1)
        let singular = PulseLocale.takesSingular(rounded)
        switch units.distanceUnit {
        case .km:
            return singular ? String(localized: "\(number) kilomètre", bundle: .module)
                : String(localized: "\(number) kilomètres", bundle: .module)
        case .mi:
            return singular ? String(localized: "\(number) mile", bundle: .module)
                : String(localized: "\(number) miles", bundle: .module)
        }
    }

    /// « 1 répétition », « 8 répétitions ».
    public static func repetitions(_ n: Int) -> String {
        count(n, singular: String(localized: "répétition", bundle: .module), plural: String(localized: "répétitions", bundle: .module))
    }

    /// « 45 secondes », « 1 minute 30 », « 2 heures 5 minutes », « 1 heure 45 minutes 7 ». Seconds that follow
    /// minutes are said without a unit; the unit stays when nothing precedes them or they follow hours alone.
    public static func duration(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        var parts: [String] = []
        if hours > 0 { parts.append(hoursText(hours)) }
        if minutes > 0 { parts.append(minutesText(minutes)) }
        if rest > 0 {
            parts.append(minutes > 0 ? "\(rest)" : secondsText(rest))
        }
        return parts.isEmpty ? secondsText(0) : parts.joined(separator: " ")
    }

    /// « 5 minutes 29 par kilomètre »; « 8 minutes 49 par mile » in a region using miles. The pace is in seconds per
    /// kilometer.
    public static func pace(secondsPerKilometer: Int, units: PulseUnits = .current) -> String {
        let seconds = units.paceSeconds(secondsPerKilometer: Double(secondsPerKilometer))
        return units.distanceUnit == .km
            ? String(localized: "\(duration(seconds: seconds)) par kilomètre", bundle: .module)
            : String(localized: "\(duration(seconds: seconds)) par mile", bundle: .module)
    }

    /// « 6 minutes 10 à 6 minutes 40 par kilomètre »; « par mile » in a region using miles: a pace range in seconds
    /// per kilometer, from fastest to slowest.
    public static func paceRange(fastest: Int, slowest: Int, units: PulseUnits = .current) -> String {
        let from = duration(seconds: units.paceSeconds(secondsPerKilometer: Double(fastest)))
        let to = duration(seconds: units.paceSeconds(secondsPerKilometer: Double(slowest)))
        return units.distanceUnit == .km
            ? String(localized: "\(from) à \(to) par kilomètre", bundle: .module)
            : String(localized: "\(from) à \(to) par mile", bundle: .module)
    }

    /// « 8 heures », « 8 heures 30 ».
    public static func clock(hour: Int, minute: Int) -> String {
        let hours = hoursText(hour)
        return minute == 0 ? hours : String(localized: "\(hours) \(minute)", bundle: .module)
    }

    /// « 9 sur 12 ».
    public static func outOf(_ value: Int, _ total: Int) -> String {
        String(localized: "\(value) sur \(total)", bundle: .module)
    }

    /// « 28 octobre »: the day and the month spelled out; « October 28 » in English.
    public static func date(_ date: Date, calendar: Calendar) -> String {
        formatted(date, calendar: calendar, template: "dMMMM")
    }

    /// « lundi »; « Monday » in English.
    public static func weekday(_ date: Date, calendar: Calendar) -> String {
        formatted(date, calendar: calendar, template: "EEEE")
    }

    // Choosing the singular with `<= 1` is the French rule; English chooses by the plural variants of the catalog.
    private static func hoursText(_ value: Int) -> String {
        value <= 1 ? String(localized: "\(value) heure", bundle: .module) : String(localized: "\(value) heures", bundle: .module)
    }

    private static func minutesText(_ value: Int) -> String {
        value <= 1
            ? String(localized: "\(value) minute", bundle: .module)
            : String(localized: "\(value) minutes", bundle: .module)
    }

    private static func secondsText(_ value: Int) -> String {
        value <= 1
            ? String(localized: "\(value) seconde", bundle: .module)
            : String(localized: "\(value) secondes", bundle: .module)
    }

    private static func formatted(_ date: Date, calendar: Calendar, template: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = PulseLocale.current
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
