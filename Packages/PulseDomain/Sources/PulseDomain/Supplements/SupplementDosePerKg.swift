import Foundation

/// How the dose of an intake is found (#182): the entered dose, or the user's ratio multiplied by their weight. Pulse never
/// suggests a ratio: it comes from the product leaflet or a health professional, Pulse only does the computation.
public enum SupplementDoseMode: Sendable, Equatable {
    case fixed
    /// A ratio per kilo of bodyweight, in the supplement's unit (g/kg, mg/kg…).
    case perKg(ratio: Double)
}

/// The result of a weight-based dose computation.
public enum SupplementDosePerKgResult: Sendable, Equatable {
    /// The rounded dose.
    case dose(Double)
    /// The dose falls below the smallest displayable step: it is not rounded up. `smallerUnit` is the unit where it would read
    /// (mg for g, µg for mg); `nil` without a smaller unit.
    case tooSmall(smallerUnit: DoseUnit?)
    /// No computation: no weight, no positive ratio, or a unit without a ratio (doses).
    case unavailable
}

/// The weight-based dose computation: ratio × weight (rounded to a tenth of a kilo), then a readable rounding relative to the dose.
public enum SupplementDosePerKg {
    /// The rounding step does not exceed 5% of the dose: rounding moves it by 2.5% at most.
    public static let maximumRelativeStep = 0.05
    /// The smallest displayable step: doses are shown with two decimals at most.
    public static let smallestStep = 0.01

    /// The readable steps, from smallest to largest: 0.01, 0.02, 0.05, 0.1, 0.25, 0.5, then 1, 2.5 and 5 × 10ⁿ.
    static let steps: [Double] = [0.01, 0.02, 0.05, 0.1, 0.25, 0.5]
        + (0...9).flatMap { power in [1.0, 2.5, 5].map { $0 * pow(10, Double(power)) } }

    /// The ratio is given per kilo in a quantity unit; « des doses par kilo » makes no sense.
    public static func supports(_ unit: DoseUnit) -> Bool {
        unit != .serving
    }

    /// The unit where a too small dose would read: mg for g, µg for mg; `nil` without a smaller unit.
    public static func smallerUnit(than unit: DoseUnit) -> DoseUnit? {
        switch unit {
        case .gram: .mg
        case .mg: .microgram
        case .microgram, .iu, .ml, .serving: nil
        }
    }

    /// The weight of the computation, the one the preview shows: rounded to a tenth of a kilo.
    public static func calculationWeight(_ weightKg: Double) -> Double {
        (weightKg * 10).rounded() / 10
    }

    /// Ratio × weight, without readable rounding (to the billionth, to erase the noise of binary decimals); `nil` without a weight
    /// or a positive, finite ratio.
    public static func rawDose(ratio: Double, weightKg: Double?) -> Double? {
        guard ratio.isFinite, ratio > 0, let weightKg, weightKg.isFinite, weightKg > 0 else { return nil }
        let raw = ratio * calculationWeight(weightKg)
        return (raw * 1_000_000_000).rounded() / 1_000_000_000
    }

    /// The full computation: the rounded dose, a dose too small to be displayed, or no computation.
    public static func calculate(ratio: Double, weightKg: Double?, unit: DoseUnit) -> SupplementDosePerKgResult {
        guard supports(unit), let raw = rawDose(ratio: ratio, weightKg: weightKg), raw > 0 else { return .unavailable }
        guard let dose = rounded(raw) else { return .tooSmall(smallerUnit: smallerUnit(than: unit)) }
        return .dose(dose)
    }

    /// The dose of an intake: ratio × weight, rounded; `nil` without a weight, without a ratio, in doses, or too small to be displayed.
    public static func dose(ratio: Double, weightKg: Double?, unit: DoseUnit) -> Double? {
        guard case .dose(let dose) = calculate(ratio: ratio, weightKg: weightKg, unit: unit) else { return nil }
        return dose
    }

    /// A dose rounded to the readable step that follows its magnitude (`step(for:)`), to the nearest; `nil` when no displayable step
    /// fits under 5% of the value (below 0.2): the dose is never rounded up.
    public static func rounded(_ value: Double) -> Double? {
        guard value.isFinite, value > 0, let step = step(for: value) else { return nil }
        if step < 1 {
            // Multiply by the integer inverse of the step: 0.35 × 100 comes out exact, 0.35 ÷ 0.01 does not.
            let perUnit = (1 / step).rounded()
            return (value * perUnit).rounded(.toNearestOrAwayFromZero) / perUnit
        }
        return (value / step).rounded(.toNearestOrAwayFromZero) * step
    }

    /// The largest readable step under 5% of the value; `nil` if even the smallest displayable step exceeds it.
    public static func step(for value: Double) -> Double? {
        let limit = value * maximumRelativeStep
        return steps.last { $0 <= limit + 1e-12 }
    }
}

extension Supplement {
    /// The dose mode: a positive ratio makes a weight-based dose, otherwise the dose is fixed.
    public var doseMode: SupplementDoseMode {
        get {
            guard let dosePerKg, dosePerKg.isFinite, dosePerKg > 0 else { return .fixed }
            return .perKg(ratio: dosePerKg)
        }
        set {
            switch newValue {
            case .fixed: dosePerKg = nil
            case .perKg(let ratio): dosePerKg = ratio
            }
        }
    }

    /// The dose of an intake for this weight: the fixed dose, or the ratio × the weight. Without a weight (or in doses, or for a
    /// dose too small to be displayed), the last saved dose, the one computed when the supplement was saved.
    public func dose(weightKg: Double?) -> Double {
        guard case .perKg(let ratio) = doseMode,
              let computed = SupplementDosePerKg.dose(ratio: ratio, weightKg: weightKg, unit: unit) else { return dose }
        return computed
    }

    /// The supplement with the dose for this weight: what the screen, the reminders and the intake read.
    public func resolvingDose(weightKg: Double?) -> Supplement {
        var resolved = self
        resolved.dose = dose(weightKg: weightKg)
        return resolved
    }
}
