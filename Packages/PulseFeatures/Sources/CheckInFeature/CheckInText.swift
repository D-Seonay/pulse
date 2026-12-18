import Foundation
import PulseDesignSystem
import PulseDomain

/// Les textes parlés du check-in. Des fonctions pures.
public enum CheckInText {
    /// « Estimation : 58 sur 100, fatigue modérée » ; « Estimation : réponds aux trois questions » tant que le score manque.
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

    /// Le titre et la phrase de la bannière. Accès à Apple Santé déjà demandé : sans aucun signal de la nuit, la montre ou un
    /// accès coupé (Apple Santé ne dit pas à Pulse qu'il est refusé) sont sans doute en cause ; avec un signal reçu mais pas
    /// assez pour un score, la bannière dit lequel et ce qui manque, au lieu d'affirmer qu'il n'y a pas de données. Jamais
    /// demandé (étape passée à l'onboarding) : la bannière dit qu'Apple Santé n'est pas connecté, sans parler d'une montre que
    /// la personne n'a peut-être pas. `missing` : les facteurs absents du calcul.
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
        // Le sommeil seul suffit à un score (`RecoveryCalculator.isEnoughForScore`) : ce qui manque, c'est presque toujours la
        // nuit, absente ou trop courte pour compter.
        let message = missing.contains(.sleep)
            ? String(localized: """
                Pulse a reçu \(names), mais pas de nuit complète (3 h de sommeil au moins). \
                Trois questions suffisent pour estimer ta récupération.
                """, bundle: .module)
            : String(localized: "Pulse a reçu \(names), pas assez pour un score. Trois questions suffisent pour estimer ta récupération.",
                     bundle: .module)
        return (String(localized: "Données de nuit incomplètes", bundle: .module), message)
    }

    /// L'icône de la bannière : une montre barrée sans aucun signal, un lit quand la montre a mesuré le cœur mais pas la nuit, un
    /// cœur quand Apple Santé n'est pas connecté.
    public static func bannerSymbol(healthRequested: Bool, missing: [Factor] = Factor.allCases) -> String {
        guard healthRequested else { return "heart.text.square" }
        return missing.count < Factor.allCases.count ? "bed.double" : "applewatch.slash"
    }

    /// « ta variabilité cardiaque », « ta fréquence cardiaque au repos », « ton sommeil » : un signal reçu de la nuit.
    private static func receivedName(_ factor: Factor) -> String {
        switch factor {
        case .hrv: String(localized: "ta variabilité cardiaque", bundle: .module)
        case .restingHeartRate: String(localized: "ta fréquence cardiaque au repos", bundle: .module)
        case .sleep: String(localized: "ton sommeil", bundle: .module)
        }
    }

    /// Vrai quand la bannière s'affiche : toujours, sauf si la personne a dit ne pas avoir de montre.
    public static func showsBanner(noWatch: Bool) -> Bool {
        !noWatch
    }

    /// Vrai quand la bannière offre « Vérifier l'accès » : accès déjà demandé et aucun signal de la nuit, le cas où l'accès
    /// peut avoir été coupé.
    public static func offersAccessCheck(healthRequested: Bool, missing: [Factor] = Factor.allCases) -> Bool {
        healthRequested && Factor.allCases.allSatisfy(missing.contains)
    }

    /// Le lien discret qui masque la bannière : « Continuer sans Apple Santé » quand Apple Santé n'est pas connecté, « Je n'ai
    /// pas de montre » quand l'accès a été demandé mais que la nuit manque.
    public static func dismissLabel(healthRequested: Bool) -> String {
        healthRequested
            ? String(localized: "Je n'ai pas de montre", bundle: .module)
            : String(localized: "Continuer sans Apple Santé", bundle: .module)
    }

    /// Ce qu'un score estimé change pour les charges : la règle de `ProgressionPolicy.make`.
    public static var increaseNote: String {
        String(localized: "Avec un score estimé, les charges ne montent ni un jour de fatigue, ni avec des douleurs marquées ou aiguës.",
               bundle: .module)
    }

    /// Ce qu'on annonce quand l'estimation devient disponible ou change ; `nil` tant qu'il manque une réponse.
    public static func announcement(score: Double?, category: RecoveryCategory?) -> String? {
        guard let score, score.isFinite, category != nil else { return nil }
        return estimation(score: score, category: category)
    }
}
