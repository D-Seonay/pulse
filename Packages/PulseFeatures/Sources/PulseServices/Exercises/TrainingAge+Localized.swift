import Foundation
import PulseDomain

extension TrainingAge {
    /// « Je débute », « Moins de 6 mois », « 6 mois à 1 an », « 1 à 2 ans », « 2 à 5 ans », « Plus de 5 ans ».
    public var localizedName: String {
        switch self {
        case .starting: String(localized: "Je débute", bundle: .module)
        case .underSixMonths: String(localized: "Moins de 6 mois", bundle: .module)
        case .sixToTwelveMonths: String(localized: "6 mois à 1 an", bundle: .module)
        case .oneToTwoYears: String(localized: "1 à 2 ans", bundle: .module)
        case .twoToFiveYears: String(localized: "2 à 5 ans", bundle: .module)
        case .overFiveYears: String(localized: "Plus de 5 ans", bundle: .module)
        }
    }
}
