import Foundation

/// The equipment settings of a weight unit: bars, available plates and default increments. Everything stays stored in
/// kilograms; the pound values are round pounds converted exactly to kilograms (45 lb → 20.4117 kg), so that the screen
/// reads back « 45 » and the plate calculation comes out right.
///
/// In pounds, the values of common US equipment: Olympic bar 45 lb, women's bar 35 lb, EZ bar 25 lb (EZ bars sold in
/// pounds weigh 15 to 25 lb), trap bar 55 lb (45 to 60 lb, 55 lb is the closest equivalent of 25 kg), plates 45, 35, 25,
/// 10, 5 and 2.5 lb, increments of 5 lb (upper body) and 10 lb (lower body), or 2.5 and 5 lb for an advanced level, as in
/// kilograms.
public enum WeightUnitDefaults {
    /// The bar weights, in the given unit (kilograms or pounds).
    public static func barWeight(_ bar: BarType, in unit: WeightUnit) -> Double {
        switch unit {
        case .kg: bar.defaultWeightKg
        case .lb:
            switch bar {
            case .olympic: 45
            case .women: 35
            case .ez: 25
            case .trap: 55
            }
        }
    }

    /// The default available plates, from heaviest to lightest, in the given unit.
    public static func plates(in unit: WeightUnit) -> [Double] {
        switch unit {
        case .kg: [25, 20, 15, 10, 5, 2.5, 1.25]
        case .lb: [45, 35, 25, 10, 5, 2.5]
        }
    }

    /// The default increment of a catalog exercise (in kilograms) for the given unit, in kilograms. In pounds, the round
    /// equivalent step, as for the profile settings: 1.25 kg → 2.5 lb, 2.5 kg → 5 lb, 5 kg → 10 lb (two pounds per
    /// kilogram), converted exactly to kilograms. Without this, a step of 2.5 kg would read « +5,5 lb ».
    public static func catalogIncrementKg(_ kilograms: Double, in unit: WeightUnit) -> Double {
        switch unit {
        case .kg: kilograms
        case .lb: PulseUnits(weightUnit: .lb).kilograms(displayed: kilograms * 2)
        }
    }

    /// The default increment pairs (upper, lower body) offered by the levels, in the given unit: beginner and intermediate,
    /// then advanced.
    public static func incrementPairs(in unit: WeightUnit) -> [(upper: Double, lower: Double)] {
        switch unit {
        case .kg: [(upper: 2.5, lower: 5), (upper: 1.25, lower: 2.5)]
        case .lb: [(upper: 5, lower: 10), (upper: 2.5, lower: 5)]
        }
    }

    /// The default increments (upper, lower body) of a level, in kilograms, for the given unit: the fine pair for an
    /// advanced level. In pounds, round pounds converted to kilograms (5 and 10 lb, or 2.5 and 5 lb).
    public static func incrementsKg(advanced: Bool, in unit: WeightUnit) -> (upper: Double, lower: Double) {
        let pair = incrementPairs(in: unit)[advanced ? 1 : 0]
        return (upper: kilograms(pair.upper, unit: unit), lower: kilograms(pair.lower, unit: unit))
    }

    /// A new profile (onboarding draft) takes the region's weight unit and that unit's default equipment (issue #195): in the
    /// United States, pounds, a 45 lb bar, plates and increments in pounds. Call it only on a profile that was just
    /// created: an existing profile keeps its setting.
    public static func applyRegionDefaults(to profile: inout UserProfile, measurementSystem: Locale.MeasurementSystem) {
        switchUnit(of: &profile, to: .regionDefault(for: measurementSystem))
    }

    /// Changes the profile's weight unit. Bars, plates and increments still equal to the old unit's default values take the
    /// new unit's; a value set by hand stays as is. Each group is judged separately: custom plates do not stop the default
    /// bars from changing.
    public static func switchUnit(of profile: inout UserProfile, to unit: WeightUnit) {
        let old = profile.weightUnit
        profile.weightUnit = unit
        guard old != unit else { return }
        swapDefaults(of: &profile, from: old, to: unit)
    }

    /// A profile already in pounds (the old kg / lb choice of the onboarding, November 2026) whose equipment stayed at the
    /// default values in kilograms: it takes the ones in pounds, as if it had just changed unit. No effect in kilograms, or
    /// once done (the equipment no longer equals the values in kilograms). Returns true if the profile changed.
    @discardableResult
    public static func adoptPoundDefaultsIfNeeded(_ profile: inout UserProfile) -> Bool {
        guard profile.weightUnit == .lb else { return false }
        let before = profile
        swapDefaults(of: &profile, from: .kg, to: .lb)
        return profile != before
    }

    private static func swapDefaults(of profile: inout UserProfile, from old: WeightUnit, to unit: WeightUnit) {
        for bar in BarType.allCases where matches(profile.barWeightKg(for: bar), barWeight(bar, in: old), unit: old) {
            profile.setBarWeightKg(kilograms(barWeight(bar, in: unit), unit: unit), for: bar)
        }
        let defaultPlates = plates(in: old)
        let current = profile.availablePlatesKg.sorted(by: >)
        if current.count == defaultPlates.count, zip(current, defaultPlates).allSatisfy({ matches($0, $1, unit: old) }) {
            profile.availablePlatesKg = plates(in: unit).map { kilograms($0, unit: unit) }
        }
        let pairs = incrementPairs(in: old)
        if let index = pairs.firstIndex(where: {
            matches(profile.upperIncrementKg, $0.upper, unit: old) && matches(profile.lowerIncrementKg, $0.lower, unit: old)
        }) {
            let next = incrementPairs(in: unit)[index]
            profile.upperIncrementKg = kilograms(next.upper, unit: unit)
            profile.lowerIncrementKg = kilograms(next.lower, unit: unit)
        }
    }

    /// A value in the given unit, in kilograms.
    static func kilograms(_ value: Double, unit: WeightUnit) -> Double {
        PulseUnits(weightUnit: unit, measurementSystem: .metric).kilograms(displayed: value)
    }

    /// True when the stored value equals the default value, up to conversion rounding.
    private static func matches(_ storedKilograms: Double, _ value: Double, unit: WeightUnit) -> Bool {
        abs(storedKilograms - kilograms(value, unit: unit)) < 0.000_5
    }
}
