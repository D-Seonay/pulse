import Foundation
import PulseDomain

/// Les textes lus par VoiceOver et par la voix des annonces, dans la langue de l'app, avec les nombres dits naturellement : jamais
/// « kg », « lb », « min », « tiret » ni d'abréviation de mois. Des fonctions pures ; chaque mot passe par le catalogue de chaînes
/// (« 135 pounds », « 5 minutes 29 per mile » en anglais), et le singulier suit la règle de la langue (`PulseLocale`).
public enum PulseSpoken {
    /// « 0 série », « 1 série », « 2 séries » : le singulier jusqu'à 1, le pluriel au-delà ; en anglais, le singulier pour 1
    /// seulement (« 0 sets »). Sert aussi à l'affichage visible.
    public static func count(_ n: Int, singular: String, plural: String) -> String {
        let number = PulseFormat.grouped(Double(n), maxFractionDigits: 0)
        let word = PulseLocale.takesSingular(Double(n)) ? singular : plural
        return String(localized: "\(number) \(word)", bundle: .module)
    }

    /// « 80 kilos », « 62,5 kilos », « 1 kilo », « 12 450 kilos » ; « 135 livres » quand l'app est en livres. La valeur est en
    /// kilos et se dit dans l'unité de `units`. Le singulier s'applique sous 2 en français (pour 1 seulement en anglais), d'après
    /// la valeur arrondie telle qu'elle est dite : 1,996 donne « 2 kilos ».
    public static func kilos(_ kg: Double, units: PulseUnits = .current) -> String {
        displayedWeight(units.displayedWeight(kilograms: kg), units: units)
    }

    /// « 62,5 kilos », « 135 livres » : une valeur déjà dans l'unité affichée (tampon du clavier, disque en livres). Deux décimales
    /// au plus, au quart ou au dixième en livres (1,25 livre reste « 1,25 »).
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

    /// « kilos » ou « livres » : l'unité de poids dite, au pluriel (« Charge en kilos »).
    public static func weightUnitName(units: PulseUnits = .current) -> String {
        units.weightUnit == .kg ? String(localized: "kilos", bundle: .module) : String(localized: "livres", bundle: .module)
    }

    /// « kilomètre » ou « mile » : l'unité de distance dite, au singulier (« à chaque kilomètre »).
    public static func distanceUnitName(units: PulseUnits = .current) -> String {
        units.distanceUnit == .km ? String(localized: "kilomètre", bundle: .module) : String(localized: "mile", bundle: .module)
    }

    /// « 8,2 kilomètres », « 1,5 kilomètre », « 1 kilomètre » ; « 5,1 miles » dans une région en miles. La valeur est en
    /// kilomètres. Une décimale au plus ; le singulier s'applique sous 2 en français (pour 1 seulement en anglais), d'après la
    /// valeur arrondie telle qu'elle est dite :
    /// 1,96 donne « 2 kilomètres ». L'arrondi au pair le plus proche est celui des formateurs qui affichent la distance :
    /// 1,45 km s'affiche « 1,4 km » et se dit « 1,4 kilomètre ».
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

    /// « 45 secondes », « 1 minute 30 », « 2 heures 5 minutes », « 1 heure 45 minutes 7 ». Les secondes qui suivent des
    /// minutes se disent sans unité ; l'unité reste quand rien ne les précède ou qu'elles suivent des heures seules.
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

    /// « 5 minutes 29 par kilomètre » ; « 8 minutes 49 par mile » dans une région en miles. L'allure est en secondes par
    /// kilomètre.
    public static func pace(secondsPerKilometer: Int, units: PulseUnits = .current) -> String {
        let seconds = units.paceSeconds(secondsPerKilometer: Double(secondsPerKilometer))
        return units.distanceUnit == .km
            ? String(localized: "\(duration(seconds: seconds)) par kilomètre", bundle: .module)
            : String(localized: "\(duration(seconds: seconds)) par mile", bundle: .module)
    }

    /// « 6 minutes 10 à 6 minutes 40 par kilomètre » ; « par mile » dans une région en miles : une fourchette d'allure en secondes
    /// par kilomètre, de la plus rapide à la plus lente.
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

    /// « 28 octobre » : le jour et le mois en toutes lettres ; « October 28 » en anglais.
    public static func date(_ date: Date, calendar: Calendar) -> String {
        formatted(date, calendar: calendar, template: "dMMMM")
    }

    /// « lundi » ; « Monday » en anglais.
    public static func weekday(_ date: Date, calendar: Calendar) -> String {
        formatted(date, calendar: calendar, template: "EEEE")
    }

    // Le choix du singulier par `<= 1` est celui du français ; l'anglais choisit par les variantes de pluriel du catalogue.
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
