import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Les textes de la vue Séances (zones de répétitions, séries par type, RPE et durée moyens, routines, objectifs) : écrits et
/// dits par VoiceOver. Des fonctions pures, testées.
extension StatsText {
    // MARK: Écarts

    /// « +0,4 par rapport aux 30 jours précédents » : l'écart du RPE moyen, en points. Sans série notée dans la fenêtre
    /// d'avant : « pas de période précédente » sans séance dedans (`previousSessions`), sinon « aucune série notée sur la
    /// période précédente ».
    static func rpeDelta(_ comparison: StatsComparison, days: Int, previousSessions: Int) -> String {
        guard let previous = comparison.previous else { return noPreviousRPE(previousSessions: previousSessions) }
        return delta(signedDecimal(comparison.value - previous), days: days)
    }

    /// « plus 0,4 par rapport aux 30 jours précédents ».
    static func rpeDeltaSpoken(_ comparison: StatsComparison, days: Int, previousSessions: Int) -> String {
        guard let previous = comparison.previous else { return noPreviousRPE(previousSessions: previousSessions) }
        return delta(spokenSigned(signedDecimal(comparison.value - previous)), days: days)
    }

    private static func noPreviousRPE(previousSessions: Int) -> String {
        previousSessions == 0 ? noPreviousPeriod
            : String(localized: "aucune série notée sur la période précédente", bundle: .module)
    }

    /// « +4 min par rapport aux 30 jours précédents » ; « pas de période précédente ».
    static func minutesDelta(_ comparison: StatsComparison, days: Int) -> String {
        guard let previous = comparison.previous else { return noPreviousPeriod }
        return delta(PulseFormat.signedInteger(comparison.value - previous, unit: "min"), days: days)
    }

    /// « plus 4 minutes par rapport aux 30 jours précédents ».
    static func minutesDeltaSpoken(_ comparison: StatsComparison, days: Int) -> String {
        guard let previous = comparison.previous else { return noPreviousPeriod }
        let minutes = Int((comparison.value - previous).rounded())
        let amount = PulseSpoken.count(abs(minutes), singular: String(localized: "minute", bundle: .module),
                                       plural: String(localized: "minutes", bundle: .module))
        let signed = minutes > 0 ? String(localized: "plus \(amount)", bundle: .module)
            : (minutes < 0 ? String(localized: "moins \(amount)", bundle: .module) : amount)
        return delta(signed, days: days)
    }

    static var noPreviousPeriod: String { String(localized: "pas de période précédente", bundle: .module) }

    private static func delta(_ value: String, days: Int) -> String {
        days == StatsPeriod.year.days
            ? String(localized: "\(value) par rapport à l'année précédente", bundle: .module)
            : String(localized: "\(value) par rapport aux \(days) jours précédents", bundle: .module)
    }

    /// « +0,4 », « −1,2 », « 0 » : une décimale.
    private static func signedDecimal(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        let number = PulseFormat.decimal(abs(rounded), maxFractionDigits: 1)
        if rounded > 0 { return "+\(number)" }
        if rounded < 0 { return "\u{2212}\(number)" }
        return number
    }

    /// « +0,4 » dit « plus 0,4 », « −1,2 » dit « moins 1,2 ».
    private static func spokenSigned(_ text: String) -> String {
        if text.hasPrefix("+") { return String(localized: "plus \(String(text.dropFirst()))", bundle: .module) }
        if text.hasPrefix("\u{2212}") { return String(localized: "moins \(String(text.dropFirst()))", bundle: .module) }
        return text
    }

    // MARK: Catégories

    /// « 1 à 5 reps », « 6 à 12 reps », « 13 reps et plus ».
    static func repZoneTitle(_ zone: RepZone) -> String {
        switch zone {
        case .low: String(localized: "1 à 5 reps", bundle: .module)
        case .medium: String(localized: "6 à 12 reps", bundle: .module)
        case .high: String(localized: "13 reps et plus", bundle: .module)
        }
    }

    /// « 1 à 5 répétitions », « 13 répétitions et plus ».
    static func repZoneSpoken(_ zone: RepZone) -> String {
        switch zone {
        case .low: String(localized: "1 à 5 répétitions", bundle: .module)
        case .medium: String(localized: "6 à 12 répétitions", bundle: .module)
        case .high: String(localized: "13 répétitions et plus", bundle: .module)
        }
    }

    /// « Normales », « Échauffement », « Dégressives », « À l'échec ».
    static func setTypeTitle(_ type: SetType) -> String {
        switch type {
        case .working: String(localized: "Normales", bundle: .module)
        case .warmup: String(localized: "Échauffement", bundle: .module)
        case .drop: String(localized: "Dégressives", bundle: .module)
        case .failure: String(localized: "À l'échec", bundle: .module)
        }
    }

    /// Le nom d'une routine ; « Séance sans titre » pour un titre vide.
    static func routineName(_ routine: RoutineCount) -> String {
        routine.name.isEmpty ? String(localized: "Séance sans titre", bundle: .module) : routine.name
    }

    /// « 1 série », « 12 séries ».
    static func setCount(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "série", bundle: .module),
                          plural: String(localized: "séries", bundle: .module))
    }

    /// « 1 séance », « 6 séances ».
    static func sessionCount(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "séance", bundle: .module),
                          plural: String(localized: "séances", bundle: .module))
    }

    /// « Encore 2 séances » (« Encore 1 séance ») avant d'afficher les zones de répétitions.
    static func sessionsToGo(_ sessions: Int) -> String {
        let missing = max(1, SessionStats.minimumSessionsForZones - sessions)
        return String(localized: "Encore \(sessionCount(missing)) sur la période", bundle: .module)
    }

    // MARK: Objectifs

    /// « 99 % » : la part des exercices atteints, arrondie à l'inférieur pour que seul un compte plein fasse 100 % (249/250
    /// fait 99 %). `nil` sans exercice qui ait un objectif.
    static func goalsRate(_ tally: GoalTally) -> String? {
        guard tally.total > 0 else { return nil }
        return PulseFormat.integer(Double(tally.reached * 100 / tally.total), unit: "%")
    }

    /// « 32/40 exercices », « 1/1 exercice ».
    static func goalsDetail(_ tally: GoalTally) -> String {
        PulseLocale.takesSingular(Double(tally.total))
            ? String(localized: "\(tally.reached)/\(tally.total) exercice", bundle: .module)
            : String(localized: "\(tally.reached)/\(tally.total) exercices", bundle: .module)
    }

    /// « 32 exercices sur 40 », « 1 exercice sur 1 ».
    static func goalsDetailSpoken(_ tally: GoalTally) -> String {
        PulseLocale.takesSingular(Double(tally.reached))
            ? String(localized: "\(tally.reached) exercice sur \(tally.total)", bundle: .module)
            : String(localized: "\(tally.reached) exercices sur \(tally.total)", bundle: .module)
    }
}
