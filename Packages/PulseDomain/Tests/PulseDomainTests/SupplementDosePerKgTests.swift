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

    /// Le pas suit la dose : le plus grand pas lisible (0,01, 0,02, 0,05, 0,1, 0,25, 0,5, puis 1, 2,5 et 5 × 10ⁿ) qui reste sous
    /// 5 % de la valeur. L'erreur d'arrondi ne dépasse donc jamais 2,5 %.
    @Test func theStepFollowsTheDose() {
        #expect(SupplementDosePerKg.step(for: 7.48) == 0.25)
        #expect(SupplementDosePerKg.step(for: 1.24) == 0.05)
        #expect(SupplementDosePerKg.step(for: 0.35) == 0.01)
        #expect(SupplementDosePerKg.step(for: 0.42) == 0.02)
        #expect(SupplementDosePerKg.step(for: 30.8) == 1)
        #expect(SupplementDosePerKg.step(for: 72.6) == 2.5)
        #expect(SupplementDosePerKg.step(for: 225) == 10)
        #expect(SupplementDosePerKg.step(for: 1_125) == 50)
        #expect(SupplementDosePerKg.step(for: 12_000) == 500)
        #expect(SupplementDosePerKg.step(for: 0.19) == nil)
    }

    @Test func dosesRoundToReadableValues() {
        #expect(SupplementDosePerKg.rounded(7.48) == 7.5)
        #expect(SupplementDosePerKg.rounded(1.24) == 1.25)
        #expect(SupplementDosePerKg.rounded(2.16) == 2.2)
        #expect(SupplementDosePerKg.rounded(9.9) == 10)
        #expect(SupplementDosePerKg.rounded(0.35) == 0.35)
        #expect(SupplementDosePerKg.rounded(0.427) == 0.42)
        #expect(SupplementDosePerKg.rounded(30.8) == 31)
        #expect(SupplementDosePerKg.rounded(72.6) == 72.5)
        #expect(SupplementDosePerKg.rounded(225) == 230)
        #expect(SupplementDosePerKg.rounded(204) == 200)
        #expect(SupplementDosePerKg.rounded(1_234) == 1_250)
        #expect(SupplementDosePerKg.rounded(24.75) == 25)
        #expect(SupplementDosePerKg.rounded(162.4) == 160)
        #expect(SupplementDosePerKg.rounded(1_125) == 1_150)
        #expect(SupplementDosePerKg.rounded(437) == 440)
    }

    /// Aucune dose arrondie ne s'écarte de plus de 2,5 % de la dose calculée, des petites aux grandes valeurs.
    @Test func roundingNeverMovesTheDoseByMoreThanTwoAndAHalfPercent() throws {
        var value = 0.2
        while value < 50_000 {
            let rounded = try #require(SupplementDosePerKg.rounded(value))
            #expect(abs(rounded - value) / value <= 0.025 + 1e-9, Comment(rawValue: "\(value) → \(rounded)"))
            value *= 1.037
        }
    }

    /// Sous le plus petit pas affichable (0,01), la valeur n'est pas remontée : pas de dose, et une unité plus petite proposée.
    @Test func aDoseTooSmallToDisplayIsBlockedWithASmallerUnit() {
        #expect(SupplementDosePerKg.rounded(0.14) == nil)
        #expect(SupplementDosePerKg.rounded(0.0075) == nil)
        #expect(SupplementDosePerKg.calculate(ratio: 0.002, weightKg: 70, unit: .gram) == .tooSmall(smallerUnit: .mg))
        #expect(SupplementDosePerKg.calculate(ratio: 0.0001, weightKg: 75, unit: .mg) == .tooSmall(smallerUnit: .microgram))
        #expect(SupplementDosePerKg.calculate(ratio: 0.001, weightKg: 75, unit: .microgram) == .tooSmall(smallerUnit: nil))
        #expect(SupplementDosePerKg.dose(ratio: 0.002, weightKg: 70, unit: .gram) == nil)
        #expect(SupplementDosePerKg.calculate(ratio: 2, weightKg: 70, unit: .mg) == .dose(140))
        #expect(SupplementDosePerKg.calculate(ratio: 0.1, weightKg: nil, unit: .gram) == .unavailable)
        #expect(SupplementDosePerKg.calculate(ratio: 0.1, weightKg: 75, unit: .serving) == .unavailable)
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
        #expect(creatine.resolvingDose(weightKg: 82).dose == 8.25)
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
