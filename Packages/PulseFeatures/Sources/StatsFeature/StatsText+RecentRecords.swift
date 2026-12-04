import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Les textes des records récents (Stats › Records) : en-tête de jour, critère, valeur, gain et pastilles, écrits et dits par
/// VoiceOver. Des fonctions pures, testées.
extension StatsText {
    // MARK: Jour

    /// « Aujourd'hui · 20 nov. », « Hier · 19 nov. », « Il y a 3 j · 17 nov. » jusqu'à 6 jours, puis la date seule (avec
    /// l'année hors de l'année en cours).
    static func recentDayTitle(_ day: Date, calendar: Calendar, today: Date) -> String {
        let date = shortDate(day, calendar: calendar, today: today)
        guard let ago = daysAgo(day, calendar: calendar, today: today) else { return date }
        return "\(ago) · \(date)"
    }

    /// « Aujourd'hui, 20 novembre », « Il y a 3 jours, 17 novembre », « 2 novembre ».
    static func recentDaySpoken(_ day: Date, calendar: Calendar, today: Date) -> String {
        let date = spokenDate(day, calendar: calendar, today: today)
        let days = dayDistance(day, calendar: calendar, today: today)
        switch days {
        case 0: return String(localized: "Aujourd'hui, \(date)", bundle: .module)
        case 1: return String(localized: "Hier, \(date)", bundle: .module)
        case 2...6: return String(localized: "Il y a \(days) jours, \(date)", bundle: .module)
        default: return date
        }
    }

    private static func daysAgo(_ day: Date, calendar: Calendar, today: Date) -> String? {
        let days = dayDistance(day, calendar: calendar, today: today)
        switch days {
        case 0: return String(localized: "Aujourd'hui", bundle: .module)
        case 1: return String(localized: "Hier", bundle: .module)
        case 2...6: return String(localized: "Il y a \(days) j", bundle: .module)
        default: return nil
        }
    }

    private static func dayDistance(_ day: Date, calendar: Calendar, today: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: today)).day ?? -1
    }

    // MARK: Critère

    /// « Charge max », « 1RM estimé », « Meilleure charge à 5 reps », « Reps à 70 kg », « Reps au poids du corps ».
    static func criterionTitle(_ criterion: RecordCriterion, loadKind: LoadKind) -> String {
        switch criterion {
        case .maxWeight:
            return String(localized: "Charge max", bundle: .module)
        case .estimatedOneRepMax:
            return String(localized: "1RM estimé", bundle: .module)
        case .weightAtReps(let reps):
            if reps <= 1 { return String(localized: "Meilleure charge à \(reps) rep", bundle: .module) }
            return String(localized: "Meilleure charge à \(reps) reps", bundle: .module)
        case .repsAtWeight(let weight):
            guard let load = loadText(weight, loadKind: loadKind) else {
                return String(localized: "Reps au poids du corps", bundle: .module)
            }
            return String(localized: "Reps à \(load)", bundle: .module)
        }
    }

    /// « 100 kg », « 115,5 kg », « 12 reps ».
    static func criterionValue(_ beaten: BeatenCriterion) -> String {
        if case .repsAtWeight = beaten.criterion {
            return String(localized: "\(Int(beaten.value.rounded())) reps", bundle: .module)
        }
        return PulseUnits.current.weight(beaten.value, maxFractionDigits: 1)
    }

    /// « premier » : un critère sans résultat d'avant. Pas « nouveau », qui marque en pied de la vue Records ce qui a été battu
    /// dans la période.
    static var firstRecordMark: String { String(localized: "premier", bundle: .module) }

    /// « +2,5 kg », « +2 reps » ; `nil` sans résultat d'avant (« premier »).
    static func gainText(_ beaten: BeatenCriterion) -> String? {
        guard let gain = beaten.gain, gain > 0 else { return nil }
        if case .repsAtWeight = beaten.criterion {
            return String(localized: "+\(Int(gain.rounded())) reps", bundle: .module)
        }
        return "+" + PulseUnits.current.weight(gain, maxFractionDigits: 1)
    }

    /// « 1RM estimé 115,5 kg », « à 5 reps 100 kg », « à 1, 3 et 5 reps 65 kg », « 12 reps à 70 kg ».
    static func pillText(_ pill: RecordPill, loadKind: LoadKind) -> String {
        switch pill {
        case .tiers(let tiers, let weight):
            let reps = frenchList(tiers.map(String.init))
            let load = PulseUnits.current.weight(weight, maxFractionDigits: 1)
            return tiers.count == 1 && PulseLocale.takesSingular(Double(tiers[0]))
                ? String(localized: "à \(reps) rep \(load)", bundle: .module)
                : String(localized: "à \(reps) reps \(load)", bundle: .module)
        case .criterion(let beaten):
            if case .repsAtWeight(let weight) = beaten.criterion {
                let count = Int(beaten.value.rounded())
                return loadText(weight, loadKind: loadKind).map { String(localized: "\(count) reps à \($0)", bundle: .module) }
                    ?? String(localized: "\(count) reps au poids du corps", bundle: .module)
            }
            return "\(criterionTitle(beaten.criterion, loadKind: loadKind)) \(criterionValue(beaten))"
        }
    }

    /// « Développé couché à la barre : charge max 100 kilos, plus 10 kilos. Aussi : maximum estimé sur une répétition 116,1
    /// kilos ; à 1, 3 et 5 répétitions 100 kilos. »
    static func recentRecordSpoken(_ line: RecentRecordLine) -> String {
        var text = "\(line.name) : \(criterionSpoken(line.main, loadKind: line.loadKind))"
        if let gain = gainSpoken(line.main) {
            text += ", " + gain
        } else {
            text += ", " + String(localized: "premier record", bundle: .module)
        }
        text += "."
        guard !line.pills.isEmpty else { return text }
        let others = line.pills.map { pillSpoken($0, loadKind: line.loadKind) }.joined(separator: " ; ")
        return text + " " + String(localized: "Aussi : \(others).", bundle: .module)
    }

    /// « charge max 100 kilos », « maximum estimé sur une répétition 116,1 kilos », « meilleure charge à 5 répétitions 100
    /// kilos », « 12 répétitions à 70 kilos ».
    private static func criterionSpoken(_ beaten: BeatenCriterion, loadKind: LoadKind) -> String {
        let kilos = PulseSpoken.kilos(oneDecimal(beaten.value))
        switch beaten.criterion {
        case .maxWeight: return String(localized: "charge max \(kilos)", bundle: .module)
        case .estimatedOneRepMax: return String(localized: "maximum estimé sur une répétition \(kilos)", bundle: .module)
        case .weightAtReps(let reps):
            return String(localized: "meilleure charge à \(PulseSpoken.repetitions(reps)) \(kilos)", bundle: .module)
        case .repsAtWeight(let weight):
            return repsAtWeightSpoken(Int(beaten.value.rounded()), weight: weight, loadKind: loadKind)
        }
    }

    private static func pillSpoken(_ pill: RecordPill, loadKind: LoadKind) -> String {
        switch pill {
        case .tiers(let tiers, let weight):
            let reps = frenchList(tiers.map(String.init))
            let word = tiers.count == 1 && PulseLocale.takesSingular(Double(tiers[0])) ? String(localized: "répétition", bundle: .module)
                : String(localized: "répétitions", bundle: .module)
            return String(localized: "à \(reps) \(word) \(PulseSpoken.kilos(weight))", bundle: .module)
        case .criterion(let beaten):
            return criterionSpoken(beaten, loadKind: loadKind)
        }
    }

    /// « plus 10 kilos », « plus 2 répétitions » ; `nil` sans résultat d'avant.
    private static func gainSpoken(_ beaten: BeatenCriterion) -> String? {
        guard let gain = beaten.gain, gain > 0 else { return nil }
        if case .repsAtWeight = beaten.criterion {
            return String(localized: "plus \(PulseSpoken.repetitions(Int(gain.rounded())))", bundle: .module)
        }
        return String(localized: "plus \(PulseSpoken.kilos(oneDecimal(gain)))", bundle: .module)
    }

    private static func repsAtWeightSpoken(_ count: Int, weight: Double, loadKind: LoadKind) -> String {
        let reps = PulseSpoken.repetitions(count)
        guard weight > 0 else { return String(localized: "\(reps) au poids du corps", bundle: .module) }
        let kilos = PulseSpoken.kilos(weight)
        return switch loadKind {
        case .external: String(localized: "\(reps) à \(kilos)", bundle: .module)
        case .bodyweight: String(localized: "\(reps) avec un lest de \(kilos)", bundle: .module)
        case .assisted: String(localized: "\(reps) avec une assistance de \(kilos)", bundle: .module)
        }
    }

    /// La charge d'un record de répétitions écrite comme dans la colonne de séance : « 70 kg », « +10 kg », « −20 kg » ;
    /// `nil` au poids du corps seul.
    private static func loadText(_ weight: Double, loadKind: LoadKind) -> String? {
        guard weight > 0 else { return loadKind == .external ? PulseUnits.current.weight(0, maxFractionDigits: 1) : nil }
        let load = PulseUnits.current.weight(weight, maxFractionDigits: 1)
        return switch loadKind {
        case .external: load
        case .bodyweight: "+" + load
        case .assisted: "\u{2212}" + load
        }
    }

    private static func oneDecimal(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    /// « 5 », « 1 et 3 », « 1, 3 et 5 ».
    static func frenchList(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        let head = items.dropLast().joined(separator: ", ")
        return String(localized: "\(head) et \(last)", bundle: .module)
    }
}
