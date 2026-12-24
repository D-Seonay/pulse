import Foundation

/// The Apple Health types where Pulse writes intakes (V1 spec §5.3); the raw value is that of `Supplement.healthKitType`.
public enum SupplementHealthType: String, Sendable, Codable, CaseIterable {
    case vitaminD = "dietaryVitaminD"
    case magnesium = "dietaryMagnesium"
    case caffeine = "dietaryCaffeine"
    case protein = "dietaryProtein"
}

extension Supplement {
    /// The Apple Health type of the supplement; `nil` without a type, or with an unknown value.
    public var healthType: SupplementHealthType? {
        healthKitType.flatMap(SupplementHealthType.init(rawValue:))
    }
}
