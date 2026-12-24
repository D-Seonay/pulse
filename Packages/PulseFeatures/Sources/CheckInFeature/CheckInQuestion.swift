import Foundation

/// The three morning check-in questions. Each answer is worth 0 to 4, 4 being the best for recovery.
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

    /// The answers in display order, with the value the score engine reads. The three scales go from worst to best for recovery: the
    /// value rises from left to right, pain included.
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

    /// The answers as a one-line scale: the box carries a number from 1 to 5, the word stays its spoken label.
    var scale: [ScaleStep] {
        options.enumerated().map { index, option in
            ScaleStep(number: String(index + 1), label: option.label, value: option.value)
        }
    }

    /// The words written at the two ends of the scale: the worst answer on the left, the best on the right.
    var scaleEnds: (worst: String, best: String) {
        (options.first?.label ?? "", options.last?.label ?? "")
    }

    /// The word of the chosen answer, written next to the question; `nil` with no answer or for an unknown value.
    func label(for value: Int?) -> String? {
        guard let value else { return nil }
        return options.first { $0.value == value }?.label
    }
}

/// One box of a question's scale: its displayed number, its word and the value the score engine reads.
struct ScaleStep: Equatable {
    let number: String
    let label: String
    let value: Int
}
