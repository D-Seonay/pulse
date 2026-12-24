import Foundation
import OnboardingFeature
import PulseDomain
import PulseServices
import Testing

/// The onboarding draft takes the region's units (issue #195); a profile already saved keeps its own.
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

    /// A draft started before this setting, or resumed after a unit choice: it is not rewritten from the region.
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

    /// An existing user (profile finished) keeps their setting: onboarding does not open and writes nothing.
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

    /// The finished flow carries the chosen profile: the root applies its unit, never that of a discarded draft.
    @Test func aFinishedDraftInTheUSCarriesPounds() async {
        let model = OnboardingFixture(measurementSystem: .us).makeModel()
        await OnboardingFixture.adoptRecommended(model)
        await model.finish()
        #expect(model.isFinished)
        #expect(model.profile.weightUnit == .lb)
    }

    /// A profile in kilograms restored from iCloud during onboarding, in the United States region: the draft in pounds is
    /// discarded, and the model's profile is the restored profile, in kilograms.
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

    /// A finished profile already there at startup: the model carries it in place of the region's new draft.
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
