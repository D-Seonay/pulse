import Foundation
import PulseDomain
import PulseServices
@testable import SupplementsFeature
import Testing

/// Les conseils sous la ligne de leur complément et le stock bas sur la ligne.
@MainActor
struct SupplementsAdviceRowTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    private func item(_ name: String, minutes: Int = 480, stock: Double? = nil, threshold: Double? = nil,
                      taken: Bool = false) -> SupplementDueItem {
        var supplement = Supplement(name: name, form: .capsule, dose: 1, unit: .gram, timing: .fixedTime, timeOfDayMinutes: minutes,
                                    days: .everyDay, order: 0, createdAt: now, updatedAt: now)
        supplement.stockDoses = stock
        supplement.lowStockThreshold = threshold
        let intake = taken
            ? SupplementIntake(supplementID: supplement.id, takenAt: now, dose: supplement.dose, createdAt: now, updatedAt: now)
            : nil
        return SupplementDueItem(supplement: supplement, moment: .morning, plannedMinutes: minutes, intake: intake)
    }

    @Test func eachAdviceGoesUnderItsSupplement() {
        let creatine = item("Créatine"), vitamin = item("Vitamine D3"), whey = item("Whey")
        let caffeine = item("Caféine", minutes: 17 * 60 + 30)
        let items = [creatine, vitamin, caffeine, whey]
        let placement = SupplementsModel.placeAdvice(SupplementCatalog.advice(for: items), items: items)
        #expect(placement.loose.isEmpty)
        #expect(placement.rows[creatine.id]?.kind == .creatineRegularity)
        #expect(placement.rows[vitamin.id]?.kind == .vitaminDWithMeal)
        #expect(placement.rows[caffeine.id]?.kind == .caffeineLate)
        #expect(placement.rows[whey.id] == nil)
    }

    @Test func oneAdvicePerKindGoesUnderTheFirstSupplementThatCarriesIt() {
        let first = item("Vitamine D3"), second = item("Vitamine D gouttes")
        let items = [first, second]
        let placement = SupplementsModel.placeAdvice(SupplementCatalog.advice(for: items), items: items)
        #expect(placement.rows.count == 1)
        #expect(placement.rows[first.id]?.kind == .vitaminDWithMeal)
    }

    @Test func anAdviceWithoutADisplayedSupplementKeepsItsCard() {
        let vitamin = item("Vitamine D3"), whey = item("Whey")
        let advice = SupplementCatalog.advice(for: [vitamin])
        let placement = SupplementsModel.placeAdvice(advice, items: [whey])
        #expect(placement.rows.isEmpty)
        #expect(placement.loose == advice)
    }

    @Test func rowAdviceIsShortAndTheFullTextStays() throws {
        let advice = try #require(SupplementCatalog.advice(for: item("Caféine", minutes: 17 * 60 + 30)))
        #expect(advice.rowText == "Après 16 h, elle peut réduire ton sommeil profond.")
        #expect(advice.text.contains("qui compte dans ton score du lendemain"))
    }

    @Test func lowStockSaysWhatIsLeft() {
        #expect(SupplementsModel.lowStockText(item("Whey", stock: 4, threshold: 5).supplement) == "4 doses restantes")
        #expect(SupplementsModel.lowStockText(item("Whey", stock: 1, threshold: 5).supplement) == "1 dose restante")
        #expect(SupplementsModel.lowStockText(item("Whey", stock: 38, threshold: 5).supplement) == nil)
        #expect(SupplementsModel.lowStockText(item("Whey").supplement) == nil)
    }

    @Test func rowLabelReadsTheStockAndTheWholeAdvice() throws {
        let whey = item("Whey", stock: 4, threshold: 5)
        #expect(SupplementsModel.rowSpoken(whey) == "Whey, 1 gramme, à 8 heures, pas pris, stock bas, 4 doses restantes")
        let vitamin = item("Vitamine D3", taken: true)
        let advice = try #require(SupplementCatalog.advice(for: vitamin))
        #expect(SupplementsModel.rowSpoken(vitamin, advice: advice)
            == "Vitamine D3, 1 gramme, à 8 heures, pris. La vitamine D s'absorbe mieux avec un repas qui contient des graisses.")
    }
}
