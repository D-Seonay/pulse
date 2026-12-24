import Foundation
import PulseDesignSystem
import PulseDomain

/// The spoken texts of the check-in. Pure functions.
public enum CheckInText {
    /// « Estimation : 58 sur 100, fatigue modérée »; « Estimation : réponds aux trois questions » while the score is missing.
    public static func estimation(score: Double?, category: RecoveryCategory?) -> String {
        let title = String(localized: "Estimation", bundle: .module)
        guard let score, score.isFinite, let category else {
            let ask = String(localized: "réponds aux trois questions", bundle: .module)
            return String(localized: "\(title) : \(ask)", bundle: .module)
        }
        let value = PulseSpoken.outOf(Int(min(max(score, 0), 100).rounded()), 100)
        let name = category.localizedName.lowercased()
        return String(localized: "\(title) : \(value), \(name)", bundle: .module)
    }

    /// The banner title and sentence. Apple Health access already requested: with no signal at all from the night, the watch or revoked
    /// access (Apple Health does not tell Pulse it was denied) are probably the cause; with a signal received but not enough for a
    /// score, the banner says which one and what is missing, instead of claiming there is no data. Never requested (step skipped in
    /// onboarding): the banner says Apple Health is not connected, without mentioning a watch the user may not have. `missing`: the
    /// factors absent from the calculation.
    public static func banner(healthRequested: Bool,
                              missing: [Factor] = Factor.allCases) -> (title: String, message: String) {
        guard healthRequested else {
            let message = String(localized: """
                Trois questions suffisent pour estimer ta récupération. Avec Apple Santé, Pulse la mesure chaque matin.
                """, bundle: .module)
            return (String(localized: "Apple Santé n'est pas connecté", bundle: .module), message)
        }
        let received = Factor.allCases.filter { !missing.contains($0) }
        guard !received.isEmpty else {
            let message = String(localized: """
                Montre déchargée ou non portée, ou accès à Apple Santé coupé ? \
                Trois questions suffisent pour estimer ta récupération.
                """, bundle: .module)
            return (String(localized: "Pas de données de nuit", bundle: .module), message)
        }
        let names = received.map(receivedName).formatted(.list(type: .and).locale(PulseLocale.current))
        // Sleep alone is enough for a score (`RecoveryCalculator.isEnoughForScore`): what is missing is almost always the night, absent or
        // too short to count.
        let message = missing.contains(.sleep)
            ? String(localized: """
                Pulse a reçu \(names), mais pas de nuit complète (3 h de sommeil au moins). \
                Trois questions suffisent pour estimer ta récupération.
                """, bundle: .module)
            : String(localized: "Pulse a reçu \(names), pas assez pour un score. Trois questions suffisent pour estimer ta récupération.",
                     bundle: .module)
        return (String(localized: "Données de nuit incomplètes", bundle: .module), message)
    }

    /// The banner icon: a crossed-out watch with no signal at all, a bed when the watch measured the heart but not the night, a heart
    /// when Apple Health is not connected.
    public static func bannerSymbol(healthRequested: Bool, missing: [Factor] = Factor.allCases) -> String {
        guard healthRequested else { return "heart.text.square" }
        return missing.count < Factor.allCases.count ? "bed.double" : "applewatch.slash"
    }

    /// « ta variabilité cardiaque », « ta fréquence cardiaque au repos », « ton sommeil »: a signal received from the night.
    private static func receivedName(_ factor: Factor) -> String {
        switch factor {
        case .hrv: String(localized: "ta variabilité cardiaque", bundle: .module)
        case .restingHeartRate: String(localized: "ta fréquence cardiaque au repos", bundle: .module)
        case .sleep: String(localized: "ton sommeil", bundle: .module)
        }
    }

    /// True when the banner is shown: always, unless the user said they have no watch.
    public static func showsBanner(noWatch: Bool) -> Bool {
        !noWatch
    }

    /// True when the banner offers « Vérifier l'accès »: access already requested and no signal from the night, the case where access
    /// may have been revoked.
    public static func offersAccessCheck(healthRequested: Bool, missing: [Factor] = Factor.allCases) -> Bool {
        healthRequested && Factor.allCases.allSatisfy(missing.contains)
    }

    /// The discreet link that hides the banner: « Continuer sans Apple Santé » when Apple Health is not connected, « Je n'ai pas de
    /// montre » when access was requested but the night is missing.
    public static func dismissLabel(healthRequested: Bool) -> String {
        healthRequested
            ? String(localized: "Je n'ai pas de montre", bundle: .module)
            : String(localized: "Continuer sans Apple Santé", bundle: .module)
    }

    /// What an estimated score changes for loads: the rule of `ProgressionPolicy.make`.
    public static var increaseNote: String {
        String(localized: "Avec un score estimé, les charges ne montent ni un jour de fatigue, ni avec des douleurs marquées ou aiguës.",
               bundle: .module)
    }

    /// What is announced when the estimate becomes available or changes; `nil` while an answer is missing.
    public static func announcement(score: Double?, category: RecoveryCategory?) -> String? {
        guard let score, score.isFinite, category != nil else { return nil }
        return estimation(score: score, category: category)
    }
}
