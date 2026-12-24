import PulseDomain
@testable import PulseRecoveryEngine
import Testing

struct PlateCalculatorTests {
    private let plates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    @Test func anExactLoadUsesTheFewestPlates() {
        let result = PlateCalculator.load(targetKg: 100, barKg: 20, availablePlatesKg: plates)
        #expect(result == .exact(PlateLoading(totalKg: 100, perSide: [25, 15])))
    }

    @Test func fewestPlatesIsNotAlwaysGreedy() {
        // 30 kg per side with 25, 15 and 10: the greedy approach takes 25 then gets stuck; two 15s do the job.
        let result = PlateCalculator.load(targetKg: 80, barKg: 20, availablePlatesKg: [25, 15, 10])
        #expect(result == .exact(PlateLoading(totalKg: 80, perSide: [15, 15])))
    }

    @Test func theBarAloneHasNoPlate() {
        #expect(PlateCalculator.load(targetKg: 20, barKg: 20, availablePlatesKg: plates)
                == .exact(PlateLoading(totalKg: 20, perSide: [])))
    }

    @Test func anImpossibleLoadGivesTheTwoClosest() {
        let result = PlateCalculator.load(targetKg: 101, barKg: 20, availablePlatesKg: plates)
        #expect(result == .approximate(lower: PlateLoading(totalKg: 100, perSide: [25, 15]),
                                       upper: PlateLoading(totalKg: 102.5, perSide: [25, 15, 1.25])))
    }

    @Test func belowTheBarOnlyTheBarIsOffered() {
        #expect(PlateCalculator.load(targetKg: 15, barKg: 20, availablePlatesKg: plates)
                == .approximate(lower: nil, upper: PlateLoading(totalKg: 20, perSide: [])))
    }

    @Test func plateOrderAndJunkValuesDoNotMatter() {
        let result = PlateCalculator.load(targetKg: 60, barKg: 20, availablePlatesKg: [1.25, 0, -5, 20, 20])
        #expect(result == .exact(PlateLoading(totalKg: 60, perSide: [20])))
    }

    @Test func withoutPlatesOnlyTheBarIsFeasible() {
        #expect(PlateCalculator.load(targetKg: 60, barKg: 20, availablePlatesKg: [])
                == .approximate(lower: PlateLoading(totalKg: 20, perSide: []), upper: nil))
    }

    @Test func poundPlatesComeOutExactInPounds() {
        let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)
        let lb = { (value: Double) in pounds.kilograms(displayed: value) }
        let platesKg = [45.0, 35, 25, 10, 5, 2.5].map(lb)
        // 135 lb entered, stored in kilograms then rounded to the hundredth of a kilogram: 61.23 kg.
        let result = PlateCalculator.load(targetKg: 61.23, barKg: lb(45), availablePlatesKg: platesKg, units: pounds)
        guard case .exact(let loading) = result else {
            Issue.record("Chargement attendu exact, obtenu \(result)")
            return
        }
        #expect(loading.perSide.map { pounds.editableWeight(kilograms: $0) } == [45])
        #expect(pounds.editableWeight(kilograms: loading.totalKg) == 135)
        #expect(abs(loading.totalKg - lb(135)) < 0.000_001)
        // 230 lb: 45 + 45 + 2.5 per side, no remainder.
        let heavier = PlateCalculator.load(targetKg: lb(230), barKg: lb(45), availablePlatesKg: platesKg, units: pounds)
        guard case .exact(let other) = heavier else {
            Issue.record("Chargement attendu exact, obtenu \(heavier)")
            return
        }
        #expect(other.perSide.map { pounds.editableWeight(kilograms: $0) } == [45, 45, 2.5])
    }
}
