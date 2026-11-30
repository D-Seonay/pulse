@testable import LiveSessionFeature
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

struct PlateCalculatorSheetTests {
    @Test func perSideTextListsThePlatesOrSaysTheBarIsAlone() {
        #expect(PlateCalculatorSheet.perSideText(PlateLoading(totalKg: 102.5, perSide: [25, 15, 1.25]))
                == "Par côté : 25 + 15 + 1,25 kg")
        #expect(PlateCalculatorSheet.perSideText(PlateLoading(totalKg: 20, perSide: [])) == "Barre seule")
    }

    /// Ouvrir le calculateur ne réécrit pas la barre : seule une barre différente de celle lue s'enregistre (issue #153).
    @Test func onlyAChangedBarIsSaved() {
        let setup = BarSetup(bar: .women, barWeightsKg: [:], platesKg: [])
        #expect(PlateCalculatorSheet.barToSave(.women, setup: setup) == nil)
        #expect(PlateCalculatorSheet.barToSave(nil, setup: setup) == nil)
        #expect(PlateCalculatorSheet.barToSave(.olympic, setup: nil) == nil)
        #expect(PlateCalculatorSheet.barToSave(.olympic, setup: setup) == .olympic)
    }
}
