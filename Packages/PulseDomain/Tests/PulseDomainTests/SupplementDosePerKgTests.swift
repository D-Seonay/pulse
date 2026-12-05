import Foundation
@testable import PulseDomain
import Testing

/// La dose selon le poids (#182) : l'utilisateur donne le ratio, Pulse ne fait que le calcul et l'arrondi.
struct SupplementDosePerKgTests {
    private static let t1 = Date(timeIntervalSince1970: 1)

    private func supplement(dose: Double = 5, unit: DoseUnit = .gram, perKg: Double? = nil) -> Supplement {
        Supplement(name: "Créatine", form: .powder, dose: dose, unit: unit, dosePerKg: perKg, timing: .fixedTime,
                   timeOfDayMinutes: 8 * 60, days: .everyDay, order: 0, createdAt: Self.t1, updatedAt: Self.t1)
    }

    // MARK: - Calcul

    @Test func ratioTimesWeight() {
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: 75, unit: .gram) == 7.5)
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: 80, unit: .gram) == 8)
        #expect(SupplementDosePerKg.dose(ratio: 3, weightKg: 68, unit: .mg) == 200)
        #expect(SupplementDosePerKg.dose(ratio: 0.2, weightKg: 75, unit: .ml) == 15)
    }

    @Test func noWeightOrNoRatioMeansNoCalculation() {
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: nil, unit: .gram) == nil)
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: 0, unit: .gram) == nil)
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: -70, unit: .gram) == nil)
        #expect(SupplementDosePerKg.dose(ratio: 0, weightKg: 75, unit: .gram) == nil)
        #expect(SupplementDosePerKg.dose(ratio: -0.1, weightKg: 75, unit: .gram) == nil)
        #expect(SupplementDosePerKg.dose(ratio: .nan, weightKg: 75, unit: .gram) == nil)
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: .infinity, unit: .gram) == nil)
    }

    /// « par dose et par kilo » n'a pas de sens : pas de calcul en doses.
    @Test func servingsHaveNoRatio() {
        #expect(!SupplementDosePerKg.supports(.serving))
        #expect(DoseUnit.allCases.filter(SupplementDosePerKg.supports) == [.gram, .mg, .microgram, .iu, .ml])
        #expect(SupplementDosePerKg.dose(ratio: 0.1, weightKg: 75, unit: .serving) == nil)
    }

    /// Le poids du calcul est celui qu'affiche l'aperçu : arrondi au dixième de kilo.
    @Test func theWeightIsRoundedToATenthOfAKilo() {
        #expect(SupplementDosePerKg.calculationWeight(74.84) == 74.8)
        #expect(SupplementDosePerKg.calculationWeight(74.85) == 74.9)
        #expect(SupplementDosePerKg.rawDose(ratio: 0.1, weightKg: 74.84) == 7.48)
    }

    // MARK: - Arrondis

    @Test func gramsRoundToReadableSteps() {
        #expect(SupplementDosePerKg.rounded(0.34, unit: .gram) == 0.3)
        #expect(SupplementDosePerKg.rounded(0.35, unit: .gram) == 0.4)
        #expect(SupplementDosePerKg.rounded(7.48, unit: .gram) == 7.5)
        #expect(SupplementDosePerKg.rounded(2.16, unit: .gram) == 2)
        #expect(SupplementDosePerKg.rounded(2.88, unit: .gram) == 3)
        #expect(SupplementDosePerKg.rounded(30.8, unit: .gram) == 31)
        #expect(SupplementDosePerKg.rounded(9.9, unit: .gram) == 10)
    }

    @Test func milligramsAndMicrogramsRoundToReadableSteps() {
        #expect(SupplementDosePerKg.rounded(225, unit: .mg) == 230)
        #expect(SupplementDosePerKg.rounded(204, unit: .mg) == 200)
        #expect(SupplementDosePerKg.rounded(1_234, unit: .mg) == 1_230)
        #expect(SupplementDosePerKg.rounded(37.4, unit: .mg) == 37)
        #expect(SupplementDosePerKg.rounded(4.3, unit: .mg) == 4.5)
        #expect(SupplementDosePerKg.rounded(0.42, unit: .mg) == 0.4)
        #expect(SupplementDosePerKg.rounded(24.75, unit: .microgram) == 25)
        #expect(SupplementDosePerKg.rounded(162.4, unit: .microgram) == 160)
    }

    @Test func internationalUnitsAndMillilitresRoundToReadableSteps() {
        #expect(SupplementDosePerKg.rounded(1_125, unit: .iu) == 1_150)
        #expect(SupplementDosePerKg.rounded(1_110, unit: .iu) == 1_100)
        #expect(SupplementDosePerKg.rounded(437, unit: .iu) == 440)
        #expect(SupplementDosePerKg.rounded(37.4, unit: .iu) == 37)
        #expect(SupplementDosePerKg.rounded(7.4, unit: .ml) == 7.5)
        #expect(SupplementDosePerKg.rounded(15.4, unit: .ml) == 15)
    }

    /// Une dose minuscule ne s'arrondit jamais à zéro.
    @Test func aTinyDoseNeverRoundsToZero() {
        #expect(SupplementDosePerKg.rounded(0.02, unit: .gram) == 0.1)
        #expect(SupplementDosePerKg.rounded(0.004, unit: .mg) == 0.1)
        #expect(SupplementDosePerKg.rounded(0.3, unit: .iu) == 1)
    }

    @Test func roundingStepsPerUnit() {
        #expect(SupplementDosePerKg.step(for: 0.5, unit: .gram) == 0.1)
        #expect(SupplementDosePerKg.step(for: 5, unit: .gram) == 0.5)
        #expect(SupplementDosePerKg.step(for: 50, unit: .gram) == 1)
        #expect(SupplementDosePerKg.step(for: 50, unit: .mg) == 1)
        #expect(SupplementDosePerKg.step(for: 500, unit: .mg) == 10)
        #expect(SupplementDosePerKg.step(for: 500, unit: .iu) == 10)
        #expect(SupplementDosePerKg.step(for: 5_000, unit: .iu) == 50)
    }

    // MARK: - Complément

    @Test func aSupplementWithoutRatioKeepsItsFixedDose() {
        let fixed = supplement(dose: 5)
        #expect(fixed.doseMode == .fixed)
        #expect(fixed.dose(weightKg: 90) == 5)
        #expect(fixed.resolvingDose(weightKg: 90) == fixed)
    }

    @Test func aPerKgSupplementUsesTheWeightOrFallsBackOnItsLastDose() {
        let creatine = supplement(dose: 7, perKg: 0.1)
        #expect(creatine.doseMode == .perKg(ratio: 0.1))
        #expect(creatine.dose(weightKg: 75) == 7.5)
        #expect(creatine.resolvingDose(weightKg: 82).dose == 8)
        #expect(creatine.dose(weightKg: nil) == 7)
        #expect(creatine.resolvingDose(weightKg: nil) == creatine)
    }

    @Test func aPerKgSupplementInServingsKeepsItsDose() {
        let whey = supplement(dose: 1, unit: .serving, perKg: 0.1)
        #expect(whey.dose(weightKg: 75) == 1)
    }

    @Test func doseModeSetsTheRatio() {
        var creatine = supplement()
        creatine.doseMode = .perKg(ratio: 0.1)
        #expect(creatine.dosePerKg == 0.1)
        creatine.doseMode = .fixed
        #expect(creatine.dosePerKg == nil)
        creatine.dosePerKg = 0
        #expect(creatine.doseMode == .fixed)
    }

    // MARK: - Export

    @Test func aRatioRoundTripsAndAnOldExportReadsAsAFixedDose() throws {
        let creatine = supplement(dose: 7.5, perKg: 0.1)
        let data = try JSONEncoder().encode(creatine)
        #expect(try JSONDecoder().decode(Supplement.self, from: data) == creatine)
        #expect(String(bytes: data, encoding: .utf8)?.contains("\"dosePerKg\":0.1") == true)

        let fixed = supplement(dose: 5)
        let fixedData = try JSONEncoder().encode(fixed)
        #expect(String(bytes: fixedData, encoding: .utf8)?.contains("dosePerKg") == false)
        #expect(try JSONDecoder().decode(Supplement.self, from: fixedData).doseMode == .fixed)
    }
}
