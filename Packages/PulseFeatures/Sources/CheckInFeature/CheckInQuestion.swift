import Foundation

/// Les trois questions du check-in du matin. Chaque réponse vaut 0 à 4, 4 étant la meilleure pour la récupération.
public enum CheckInQuestion: CaseIterable, Sendable, Hashable {
    case sleep
    case pain
    case motivation

    public var title: String {
        switch self {
        case .sleep: String(localized: "Ton sommeil cette nuit", bundle: .module)
        case .pain: String(localized: "Courbatures et douleurs", bundle: .module)
        case .motivation: String(localized: "Motivation à t'entraîner", bundle: .module)
        }
    }

    /// Les réponses dans l'ordre affiché, avec la valeur que lit le moteur de score. Les trois échelles vont de la pire à la
    /// meilleure pour la récupération : la valeur monte de gauche à droite, douleurs comprises.
    public var options: [(label: String, value: Int)] {
        switch self {
        case .sleep:
            [
                (String(localized: "Mauvais", bundle: .module), 0),
                (String(localized: "Moyen", bundle: .module), 1),
                (String(localized: "Correct", bundle: .module), 2),
                (String(localized: "Bon", bundle: .module), 3),
                (String(localized: "Excellent", bundle: .module), 4)
            ]
        case .pain:
            [
                (String(localized: "Douleur aiguë", bundle: .module), 0),
                (String(localized: "Marquées", bundle: .module), 1),
                (String(localized: "Modérées", bundle: .module), 2),
                (String(localized: "Légères", bundle: .module), 3),
                (String(localized: "Aucune", bundle: .module), 4)
            ]
        case .motivation:
            [
                (String(localized: "Zéro", bundle: .module), 0),
                (String(localized: "Faible", bundle: .module), 1),
                (String(localized: "Moyenne", bundle: .module), 2),
                (String(localized: "Bonne", bundle: .module), 3),
                (String(localized: "À fond", bundle: .module), 4)
            ]
        }
    }

    /// Les réponses comme une échelle sur une ligne : la case porte un numéro de 1 à 5, le mot reste son étiquette parlée.
    var scale: [ScaleStep] {
        options.enumerated().map { index, option in
            ScaleStep(number: String(index + 1), label: option.label, value: option.value)
        }
    }

    /// Les mots écrits aux deux bouts de l'échelle : la pire réponse à gauche, la meilleure à droite.
    var scaleEnds: (worst: String, best: String) {
        (options.first?.label ?? "", options.last?.label ?? "")
    }

    /// Le mot de la réponse choisie, écrit à côté de la question ; `nil` sans réponse ou pour une valeur inconnue.
    func label(for value: Int?) -> String? {
        guard let value else { return nil }
        return options.first { $0.value == value }?.label
    }
}

/// Une case de l'échelle d'une question : son numéro affiché, son mot et la valeur que lit le moteur de score.
struct ScaleStep: Equatable {
    let number: String
    let label: String
    let value: Int
}
