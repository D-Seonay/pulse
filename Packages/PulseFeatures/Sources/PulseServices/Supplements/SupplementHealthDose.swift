import Foundation
import PulseDomain

/// The dose of an intake in the unit of its Apple Health type (spec M5 §6): µg for vitamin D, mg for magnesium and
/// caffeine, g for protein. `nil` when the unit does not convert (ml, dose): nothing is written.
public enum SupplementHealthDose {
    /// 1 µg of vitamin D is 40 IU.
    static let vitaminDUnitsPerMicrogram = 40.0

    public static func amount(dose: Double, unit: DoseUnit, type: SupplementHealthType) -> Double? {
        guard dose > 0 else { return nil }
        if unit == .iu { return type == .vitaminD ? dose / vitaminDUnitsPerMicrogram : nil }
        guard let from = exponent(of: unit) else { return nil }
        // Power of ten to the type's unit, without going through the gram: 0.3 g gives exactly 300 mg.
        return dose * pow(10, Double(from - targetExponent(of: type)))
    }

    /// The power of ten of a mass unit in grams; `nil` for non-mass units.
    private static func exponent(of unit: DoseUnit) -> Int? {
        switch unit {
        case .gram: 0
        case .mg: -3
        case .microgram: -6
        case .iu, .ml, .serving: nil
        }
    }

    private static func targetExponent(of type: SupplementHealthType) -> Int {
        switch type {
        case .vitaminD: -6
        case .magnesium, .caffeine: -3
        case .protein: 0
        }
    }
}
