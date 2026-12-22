import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Les phrases qui remplacent des lignes vides : les catégories à zéro sous des barres, les mois sous la grille d'assiduité.
/// Des fonctions pures, testées en français et en anglais. Une tuile sans valeur, elle, dit pourquoi à sa place
/// (`StatsEmptyNote`).
extension StatsText {
    // MARK: Listes

    /// « A », « A ou B », « A, B ou C ».
    static func orList(_ items: [String]) -> String {
        items.formatted(.list(type: .or).locale(PulseLocale.current))
    }

    // MARK: Catégories à zéro

    /// « Aucune série d'échauffement, dégressive ou à l'échec. » : les types sans série validée, d'une phrase sous les barres,
    /// à la place d'une ligne et d'une barre vide chacun. `nil` quand aucun type n'est à zéro.
    static func noSets(types: [SetType]) -> String? {
        noSets(types.map { type in
            switch type {
            case .working: String(localized: "normale", bundle: .module)
            case .warmup: String(localized: "d'échauffement", bundle: .module)
            case .drop: String(localized: "dégressive", bundle: .module)
            case .failure: String(localized: "à l'échec", bundle: .module)
            }
        })
    }

    /// « Aucune série de 13 reps et plus. », « Aucune série de 1 à 5 reps ou 13 reps et plus. » : les zones de répétitions
    /// sans série. `nil` quand aucune zone n'est à zéro.
    static func noSets(zones: [RepZone]) -> String? {
        guard !zones.isEmpty else { return nil }
        return String(localized: "Aucune série de \(orList(zones.map(repZoneTitle))).", bundle: .module)
    }

    private static func noSets(_ kinds: [String]) -> String? {
        guard !kinds.isEmpty else { return nil }
        return String(localized: "Aucune série \(orList(kinds)).", bundle: .module)
    }

    // MARK: Assiduité

    /// « Début de séance le plus fréquent : 18 h ».
    static func usualHourLine(_ hour: Int) -> String {
        let time = String(localized: "\(hour) h", bundle: .module)
        return String(localized: "Début de séance le plus fréquent : \(time)", bundle: .module)
    }

    /// La même, dite : « Début de séance le plus fréquent : 18 heures ».
    static func usualHourSpoken(_ hour: Int) -> String {
        String(localized: "Début de séance le plus fréquent : \(PulseSpoken.clock(hour: hour, minute: 0))", bundle: .module)
    }

    /// Le repère de date de la grille d'assiduité : pour chaque colonne (une semaine), le mois qui y commence, en court
    /// (« nov. »), sinon `nil`. Un mois qui commence un jour à venir de la semaine en cours n'est pas encore écrit.
    static func attendanceMonthLabels(weeks: [[AttendanceDay]], calendar: Calendar) -> [String?] {
        var style = Date.FormatStyle.dateTime.month(.abbreviated)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return weeks.map { week in
            week.first { !$0.isFuture && calendar.component(.day, from: $0.date) == 1 }.map { $0.date.formatted(style) }
        }
    }
}
