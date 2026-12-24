import Foundation
@testable import PulseDomain
import Testing

/// The units of a new profile based on the region (issue #195): pounds, feet and inches in the United States; kilograms, feet and
/// inches in the United Kingdom; kilograms and centimeters elsewhere.
@Suite("Default units of the region")
struct RegionUnitsTests {
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)

    private func lb(_ kilograms: Double) -> Double {
        (pounds.displayedWeight(kilograms: kilograms) * 1_000).rounded() / 1_000
    }

    @Test("the weight unit: pounds in the United States, kilos in the United Kingdom and in metric regions")
    func weightUnitFollowsTheRegion() {
        #expect(WeightUnit.regionDefault(for: .us) == .lb)
        #expect(WeightUnit.regionDefault(for: .uk) == .kg)
        #expect(WeightUnit.regionDefault(for: .metric) == .kg)
    }

    @Test("the height: feet and inches in the United States and the United Kingdom, centimeters elsewhere")
    func heightUnitFollowsTheRegion() {
        #expect(PulseUnits(measurementSystem: .us).heightUnit == .feetAndInches)
        #expect(PulseUnits(measurementSystem: .uk).heightUnit == .feetAndInches)
        #expect(PulseUnits(measurementSystem: .metric).heightUnit == .centimeters)
    }

    @Test("a new US profile: pounds, 45 lb bar, plates and increments in pounds")
    func aNewProfileInTheUSIsInPounds() {
        var profile = UserProfile()
        WeightUnitDefaults.applyRegionDefaults(to: &profile, measurementSystem: .us)
        #expect(profile.weightUnit == .lb)
        #expect(lb(profile.barWeightKg) == 45)
        #expect(profile.availablePlatesKg.map(lb) == [45, 35, 25, 10, 5, 2.5])
        #expect(lb(profile.upperIncrementKg) == 5 && lb(profile.lowerIncrementKg) == 10)
    }

    @Test("a new British or metric profile stays in kilos, equipment unchanged")
    func aNewProfileElsewhereStaysInKilograms() {
        for system in [Locale.MeasurementSystem.uk, .metric] {
            var profile = UserProfile()
            WeightUnitDefaults.applyRegionDefaults(to: &profile, measurementSystem: system)
            #expect(profile == UserProfile(id: profile.id, createdAt: profile.createdAt, updatedAt: profile.updatedAt))
        }
    }

    @Test("the increments of a level, in the unit of the profile")
    func levelIncrementsFollowTheUnit() {
        let kilos = WeightUnitDefaults.incrementsKg(advanced: false, in: .kg)
        #expect(kilos.upper == 2.5 && kilos.lower == 5)
        let fineKilos = WeightUnitDefaults.incrementsKg(advanced: true, in: .kg)
        #expect(fineKilos.upper == 1.25 && fineKilos.lower == 2.5)
        let inPounds = WeightUnitDefaults.incrementsKg(advanced: false, in: .lb)
        #expect(lb(inPounds.upper) == 5 && lb(inPounds.lower) == 10)
        let fineInPounds = WeightUnitDefaults.incrementsKg(advanced: true, in: .lb)
        #expect(lb(fineInPounds.upper) == 2.5 && lb(fineInPounds.lower) == 5)
    }

    // MARK: - Feet and inches

    @Test("centimeters to feet and inches, to the nearest inch")
    func centimetersToFeetAndInches() {
        #expect(ImperialHeight(centimeters: 180) == ImperialHeight(feet: 5, inches: 11))
        #expect(ImperialHeight(centimeters: 178) == ImperialHeight(feet: 5, inches: 10))
        #expect(ImperialHeight(centimeters: 152.4) == ImperialHeight(feet: 5, inches: 0))
        // 182.4 cm is 71.8 inches: 6 feet 0, never « 5 pieds 12 ».
        #expect(ImperialHeight(centimeters: 182.4) == ImperialHeight(feet: 6, inches: 0))
        #expect(ImperialHeight(centimeters: .nan) == ImperialHeight(feet: 0, inches: 0))
        #expect(ImperialHeight(centimeters: -20) == ImperialHeight(feet: 0, inches: 0))
    }

    @Test("feet and inches to centimeters; inches beyond 11 carried over to the feet")
    func feetAndInchesToCentimeters() {
        #expect(abs(ImperialHeight(feet: 5, inches: 11).centimeters - 180.34) < 0.000_1)
        #expect(ImperialHeight(feet: 6, inches: 0).centimeters == 182.88)
        #expect(ImperialHeight(feet: 0, inches: 71) == ImperialHeight(feet: 5, inches: 11))
        #expect(ImperialHeight(feet: -2, inches: 3) == ImperialHeight(feet: 0, inches: 0))
    }

    @Test("an unedited height keeps its value in centimeters; once edited, it lands on a whole inch")
    func editingKeepsOrSnaps() {
        // Same feet and inches as before: the stored value (Apple Health's, for example) stays.
        #expect(ImperialHeight.centimeters(feet: 5, inches: 10, replacing: 178) == 178)
        #expect(ImperialHeight.centimeters(feet: 5, inches: 11, replacing: 178).map { abs($0 - 180.34) < 0.000_1 } == true)
        #expect(ImperialHeight.centimeters(feet: 5, inches: nil, replacing: nil) == 152.4)
        #expect(ImperialHeight.centimeters(feet: nil, inches: 4, replacing: 178) == nil)
    }

    /// The choice stays within the accepted range (100 to 250 cm, or 3 ft 4 in to 8 ft 2 in): choosing « 3 pi » with no height gives
    /// 3 ft 4 in, not 3 ft 0 in, which Settings would refuse, leaving the inches unreachable.
    @Test("when the feet change, the inches come back into the accepted range")
    func theChoiceIsClampedToTheAcceptedRange() {
        let low = ImperialHeight(feet: 3, inches: 4).centimeters
        let high = ImperialHeight(feet: 8, inches: 2).centimeters
        #expect(ImperialHeight.centimeters(feet: 3, inches: nil, replacing: nil) == low)
        #expect(ImperialHeight.centimeters(feet: 3, inches: 2, replacing: ImperialHeight(feet: 4, inches: 2).centimeters) == low)
        #expect(ImperialHeight.centimeters(feet: 3, inches: 11, replacing: low) == ImperialHeight(feet: 3, inches: 11).centimeters)
        #expect(ImperialHeight.centimeters(feet: 8, inches: 5, replacing: ImperialHeight(feet: 7, inches: 5).centimeters) == high)
        #expect(ImperialHeight.centimeters(feet: 8, inches: 1, replacing: high) == ImperialHeight(feet: 8, inches: 1).centimeters)
        #expect(ImperialHeight.centimeters(feet: 2, inches: 0, replacing: nil) == low)
        #expect(ImperialHeight.centimeters(feet: 9, inches: 0, replacing: nil) == high)
        for feet in 3...8 {
            for inches in 0..<12 {
                let centimeters = ImperialHeight.centimeters(feet: feet, inches: inches, replacing: nil) ?? 0
                #expect(HeightLimits.centimeters.contains(centimeters), "\(feet) ft \(inches) in")
            }
        }
    }
}
