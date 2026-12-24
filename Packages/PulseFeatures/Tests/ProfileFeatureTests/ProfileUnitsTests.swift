import Foundation
@testable import ProfileFeature
import PulseDomain
import Testing

/// The profile weight inputs in pounds: conversions, bounds, plates and texts. Units are always passed explicitly (or by a
/// scope): never the app's global unit, which other tests read in parallel.
struct ProfileUnitsTests {
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)
    private let kilos = PulseUnits(weightUnit: .kg, measurementSystem: .metric)

    @Test func aWeighInTypedInPoundsIsStoredInKilograms() {
        let draft = WeighInDraft(weightText: "172,5", date: ProfileTestClock.now)
        let stored = draft.weightKg(units: pounds)
        #expect(stored.map { abs($0 - 78.244) < 0.001 } == true)
        #expect(draft.weightKg(units: kilos) == 172.5)
        #expect(ProfileUnits.weightText(kilograms: pounds.kilograms(displayed: 172.5), units: pounds) == "172,5")
        #expect(ProfileUnits.weightText(kilograms: 78.4, units: kilos) == "78,4")
    }

    @Test func theWeighInPromptFollowsTheUnit() {
        #expect(ProfileUnits.weighInPrompt(units: kilos) == "78,4")
        #expect(ProfileUnits.weighInPrompt(units: pounds) == "172,8")
    }

    @Test func weighInBoundsAndMessagesFollowTheUnit() {
        #expect(ProfileUnits.weighInBounds(units: pounds) == (45, 881))
        #expect(ProfileUnits.invalidWeightMessage(units: pounds) == "Entre un poids entre 45 et 881 livres.")
        #expect(ProfileUnits.invalidWeightMessage(units: kilos) == "Entre un poids entre 20 et 400 kilos.")
        #expect(ProfileUnits.weighInHeader(units: pounds) == "Poids en livres")
        #expect(ProfileUnits.weightFieldLabel(units: pounds) == "Poids, en livres")
        #expect(ProfileUnits.invalidPlatesMessage(units: pounds) == "Garde au moins un disque et une barre de plus de 0 livre.")
        #expect(ProfileUnits.platesTitle(units: pounds) == "Disques disponibles (lb)")
        // Run announcements stay per kilometer, even in miles.
        #expect(ProfileUnits.runAnnouncementsFooter == "Une phrase dite à chaque kilomètre : la distance, le temps et l'allure.")
    }

    @Test func storedPlatesMissingFromTheListStayVisible() {
        // Plates in kilograms set by hand remain after switching to pounds: 25 kg reads 55.1 lb and must stay visible.
        let options = ProfileUnits.plateOptions(units: pounds, available: [25, 20])
        #expect(options.contains { $0.kilograms == 25 && $0.label == "55,1" })
        #expect(options.contains { $0.kilograms == 20 && $0.label == "44,1" })
        #expect(options.map(\.kilograms) == options.map(\.kilograms).sorted(by: >))
    }

    @Test func poundPlatesAreOfferedAsExactKilogramsAndMatchTheStoredOnes() {
        var profile = UserProfile()
        WeightUnitDefaults.switchUnit(of: &profile, to: .lb)
        let options = ProfileUnits.plateOptions(units: pounds, available: profile.availablePlatesKg)
        #expect(options.map(\.label) == ["55", "45", "35", "25", "15", "10", "5", "2,5", "1,25"])
        // The default plates in pounds are recognized as they are stored.
        let stored = Set(profile.availablePlatesKg)
        #expect(options.filter { stored.contains($0.kilograms) }.count == 6)
        #expect(ProfileUnits.plateOptions(units: kilos, available: []).map(\.kilograms) == SessionSettingsSection.plateChoices)
    }

    @Test func settingsStepsAreInTheDisplayedUnit() {
        #expect(ProfileUnits.barRange(units: pounds) == 5...90 && ProfileUnits.barStep(units: pounds) == 1)
        #expect(ProfileUnits.incrementRange(units: pounds) == 1...25)
        #expect(ProfileUnits.barRange(units: kilos) == 2...40 && ProfileUnits.barStep(units: kilos) == 0.5)
        #expect(ProfileUnits.displayed(pounds.kilograms(displayed: 45), units: pounds) == 45)
        PulseUnits.$scoped.withValue(pounds) {
            #expect(ProfileText.plateSpoken(pounds.kilograms(displayed: 45)) == "45 livres")
            #expect(ProfileText.weightFieldLabel == "Poids, en livres")
        }
    }
}
