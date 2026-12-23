import Foundation

/// The unit of the entered height: centimeters, or feet and inches in a region with the US or UK measurement system
/// (issue #195). The height stays stored in centimeters (`UserProfile.heightCm`).
public enum HeightUnit: String, Sendable, CaseIterable {
    case centimeters
    case feetAndInches
}

/// A height in whole feet and inches: 5 feet 11 inches. Always normalized: never negative, inches from 0 to 11.
public struct ImperialHeight: Sendable, Equatable {
    static let centimetersPerInch = 2.54
    static let inchesPerFoot = 12

    public let feet: Int
    public let inches: Int

    /// Inches beyond 11 carry over to feet (0 feet 71 inches: 5 feet 11); a negative total gives zero.
    public init(feet: Int, inches: Int) {
        let total = max(0, feet * Self.inchesPerFoot + inches)
        self.feet = total / Self.inchesPerFoot
        self.inches = total % Self.inchesPerFoot
    }

    /// Centimeters, to the nearest inch; zero for a negative or non-finite value.
    public init(centimeters: Double) {
        let total = (centimeters / Self.centimetersPerInch).rounded()
        guard total.isFinite, total > 0, total < 10_000 else {
            self.init(feet: 0, inches: 0)
            return
        }
        self.init(feet: 0, inches: Int(total))
    }

    public var centimeters: Double {
        Double(feet * Self.inchesPerFoot + inches) * Self.centimetersPerInch
    }

    /// The height to store after a choice of feet and inches. No feet, no height. The same feet and inches as the stored
    /// height keep it as is (178 cm read from Apple Health stay 178, not 177.8); otherwise, the whole inch, clamped into the
    /// accepted range (`HeightLimits`): « 3 pi » gives 3 ft 4 in, « 8 pi » at most 8 ft 2 in. Without this, the first choice
    /// of feet would be refused and the inches would stay unreachable.
    public static func centimeters(feet: Int?, inches: Int?, replacing stored: Double?) -> Double? {
        guard let feet else { return nil }
        let chosen = ImperialHeight(feet: feet, inches: inches ?? 0)
        if let stored, ImperialHeight(centimeters: stored) == chosen { return stored }
        let total = chosen.feet * inchesPerFoot + chosen.inches
        let range = HeightLimits.inches
        return Double(min(max(total, range.lowerBound), range.upperBound)) * centimetersPerInch
    }
}

/// The accepted heights: 100 to 250 cm, that is 40 to 98 whole inches (3 ft 4 in to 8 ft 2 in).
public enum HeightLimits {
    public static let centimeters = 100.0...250.0
    /// The whole inches whose height falls within `centimeters`.
    public static let inches: ClosedRange<Int> = {
        let low = Int((centimeters.lowerBound / ImperialHeight.centimetersPerInch).rounded(.up))
        let high = Int((centimeters.upperBound / ImperialHeight.centimetersPerInch).rounded(.down))
        return low...high
    }()
}

extension WeightUnit {
    /// The weight unit of a new profile from the region's measurement system: pounds in the United States, kilograms
    /// elsewhere. In the United Kingdom too: gyms there load in kilograms, even if distances are in miles and height in feet.
    public static func regionDefault(for measurementSystem: Locale.MeasurementSystem) -> WeightUnit {
        measurementSystem == .us ? .lb : .kg
    }
}
