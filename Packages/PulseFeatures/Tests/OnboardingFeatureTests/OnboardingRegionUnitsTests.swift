import Foundation
import OnboardingFeature
import PulseDomain
import PulseServices
import Testing

/// Le brouillon de l'onboarding prend les unités de la région (issue #195) ; un profil déjà enregistré garde les siennes.
@MainActor
struct OnboardingRegionUnitsTests {
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .us)

    private func lb(_ kilograms: Double) -> Double {
        (pounds.displayedWeight(kilograms: kilograms) * 1_000).rounded() / 1_000
    }

    @Test func aDraftInTheUSIsInPoundsFeetAndInches() async throws {
        let fixture = OnboardingFixture(measurementSystem: .us)
        let model = fixture.makeModel()
        await model.start()
        #expect(model.profile.weightUnit == .lb)
        #expect(lb(model.profile.barWeightKg) == 45)
        #expect(model.profile.availablePlatesKg.map(lb) == [45, 35, 25, 10, 5, 2.5])
        #expect(model.units.weightUnit == .lb)
        #expect(model.units.heightUnit == .feetAndInches)
        #expect(model.units.distanceUnit == .mi)
        await model.begin()
        #expect(try await fixture.profiles.load()?.weightUnit == .lb)
    }

    @Test func aDraftInTheUKIsInKilogramsFeetAndInches() async {
        let model = OnboardingFixture(measurementSystem: .uk).makeModel()
        await model.start()
        #expect(model.profile.weightUnit == .kg)
        #expect(model.profile.barWeightKg == 20)
        #expect(model.units.weightUnit == .kg)
        #expect(model.units.heightUnit == .feetAndInches)
    }

    @Test func aDraftInAMetricRegionIsInKilogramsAndCentimeters() async {
        let model = OnboardingFixture(measurementSystem: .metric).makeModel()
        await model.start()
        #expect(model.profile.weightUnit == .kg)
        #expect(model.profile.barWeightKg == 20)
        #expect(model.profile.availablePlatesKg == [25, 20, 15, 10, 5, 2.5, 1.25])
        #expect(model.units.heightUnit == .centimeters)
        #expect(model.units.distanceUnit == .km)
    }

    /// Un brouillon commencé avant ce réglage, ou repris après un choix d'unité : il n'est pas réécrit d'après la région.
    @Test func aSavedDraftKeepsItsUnit() async throws {
        let fixture = OnboardingFixture(measurementSystem: .us)
        try await fixture.profiles.save(UserProfile(firstName: "Léa", weightUnit: .kg, createdAt: OnboardingClock.now))
        fixture.stepStore.save(.profile)
        let model = fixture.makeModel()
        await model.start()
        #expect(model.profile.weightUnit == .kg)
        #expect(model.profile.barWeightKg == 20)
        #expect(model.units.weightUnit == .kg)
    }

    /// Un utilisateur existant (profil terminé) garde son réglage : l'onboarding ne s'ouvre pas et n'écrit rien.
    @Test func anExistingUserKeepsTheirUnit() async throws {
        let fixture = OnboardingFixture(measurementSystem: .us)
        let existing = OnboardingFixture.completedProfile()
        try await fixture.profiles.save(existing)
        let model = fixture.makeModel()
        await model.start()
        #expect(model.isFinished)
        #expect(try await fixture.profiles.load() == existing)
    }

    @Test func incrementsOfTheLevelAreInTheDraftUnit() async {
        let model = OnboardingFixture(measurementSystem: .us).makeModel()
        await model.start()
        await model.begin()
        await model.skipHealth()
        await model.continueFromProfile()
        #expect(lb(model.profile.upperIncrementKg) == 5 && lb(model.profile.lowerIncrementKg) == 10)
        model.goBack()
        model.setTrainingAge(.overFiveYears)
        await model.continueFromProfile()
        #expect(model.profile.strengthLevel == .advanced)
        #expect(lb(model.profile.upperIncrementKg) == 2.5 && lb(model.profile.lowerIncrementKg) == 5)
    }

    @Test func incrementsStayInKilogramsElsewhere() async {
        let model = OnboardingFixture(measurementSystem: .uk).makeModel()
        await model.start()
        await model.begin()
        await model.skipHealth()
        await model.continueFromProfile()
        #expect(model.profile.upperIncrementKg == 2.5 && model.profile.lowerIncrementKg == 5)
    }

    /// Le parcours terminé porte le profil retenu : la racine applique son unité, jamais celle d'un brouillon écarté.
    @Test func aFinishedDraftInTheUSCarriesPounds() async {
        let model = OnboardingFixture(measurementSystem: .us).makeModel()
        await OnboardingFixture.adoptRecommended(model)
        await model.finish()
        #expect(model.isFinished)
        #expect(model.profile.weightUnit == .lb)
    }

    /// Un profil en kilos restauré depuis iCloud pendant l'onboarding, en région États-Unis : le brouillon en livres est écarté,
    /// et le profil du modèle est le profil restauré, en kilos.
    @Test func aRestoredProfileReplacesTheDraftAndItsUnit() async throws {
        let fixture = OnboardingFixture(measurementSystem: .us)
        let model = fixture.makeModel()
        await model.start()
        await model.begin()
        #expect(model.profile.weightUnit == .lb)
        let restored = OnboardingFixture.completedProfile()
        try await fixture.profiles.save(restored)
        #expect(await model.checkForRestoredProfile())
        #expect(model.isFinished)
        #expect(model.profile == restored)
        #expect(model.profile.weightUnit == .kg)
    }

    /// Un profil terminé déjà là au démarrage : le modèle le porte à la place du brouillon neuf de la région.
    @Test func aCompletedProfileAtStartReplacesTheRegionDraft() async throws {
        let fixture = OnboardingFixture(measurementSystem: .us)
        let existing = OnboardingFixture.completedProfile()
        try await fixture.profiles.save(existing)
        let model = fixture.makeModel()
        #expect(model.profile.weightUnit == .lb)
        await model.start()
        #expect(model.profile == existing)
    }
}
