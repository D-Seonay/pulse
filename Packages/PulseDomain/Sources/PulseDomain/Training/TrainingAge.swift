import Foundation

/// Strength training experience (issue #150), optional: it sets the start of training for the projected trend.
public enum TrainingAge: String, Sendable, Codable, CaseIterable {
    case starting
    case underSixMonths
    case sixToTwelveMonths
    case oneToTwoYears
    case twoToFiveYears
    case overFiveYears

    /// The flat duration used, in months: 0, 3, 9, 18, 42 (3.5 years) and 72 (6 years).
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

    /// The strength level derived from it: experience is the only question asked. Under a year: beginner; 1 to 2 years:
    /// intermediate; 2 years and more: advanced (2 to 5 years count as a flat 42 months, beyond 3 years).
    public var strengthLevel: TrainingLevel {
        switch self {
        case .starting, .underSixMonths, .sixToTwelveMonths: .beginner
        case .oneToTwoYears: .intermediate
        case .twoToFiveYears, .overFiveYears: .advanced
        }
    }
}
