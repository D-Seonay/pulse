import Foundation

/// The muscle map figure, taken from the sex in the profile. « Autre » gives the female figure, the one the app showed
/// before this choice.
public enum MuscleMapFigure: String, Sendable, Codable, CaseIterable {
    case female
    case male

    public init(sex: Sex) {
        switch sex {
        case .male: self = .male
        case .female, .unspecified: self = .female
        }
    }
}
