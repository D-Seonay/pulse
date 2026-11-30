import Foundation

/// L'ancienneté en musculation (issue #150), facultative : elle fixe le début de l'entraînement de la tendance projetée.
public enum TrainingAge: String, Sendable, Codable, CaseIterable {
    case starting
    case underSixMonths
    case sixToTwelveMonths
    case oneToTwoYears
    case twoToFiveYears
    case overFiveYears

    /// La durée forfaitaire retenue, en mois : 0, 3, 9, 18, 42 (3 ans et demi) et 72 (6 ans).
    public var months: Int {
        switch self {
        case .starting: 0
        case .underSixMonths: 3
        case .sixToTwelveMonths: 9
        case .oneToTwoYears: 18
        case .twoToFiveYears: 42
        case .overFiveYears: 72
        }
    }

    /// Le niveau en musculation qui s'en déduit : l'ancienneté est la seule question posée. Moins d'un an : débutant ; 1 à
    /// 2 ans : intermédiaire ; 2 ans et plus : confirmé (2 à 5 ans comptent 42 mois forfaitaires, au-delà de 3 ans).
    public var strengthLevel: TrainingLevel {
        switch self {
        case .starting, .underSixMonths, .sixToTwelveMonths: .beginner
        case .oneToTwoYears: .intermediate
        case .twoToFiveYears, .overFiveYears: .advanced
        }
    }
}
