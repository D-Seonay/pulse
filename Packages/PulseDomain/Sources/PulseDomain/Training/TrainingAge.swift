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
}
