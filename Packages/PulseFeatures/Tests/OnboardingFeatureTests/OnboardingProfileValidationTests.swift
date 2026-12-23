import Foundation
import OnboardingFeature
import PulseDomain
import PulseServices
import Testing

/// The profile step refuses a height or weight outside the Settings bounds (100 to 250 cm) and the weigh-in bounds (20 to
/// 400 kg): « 1780 » cm no longer passes. The message follows the field's unit; an empty field stays allowed.
@MainActor
struct OnboardingProfileValidationTests {
    private func modelAtProfileStep(measurementSystem: Locale.MeasurementSystem = .metric) async -> OnboardingModel {
        let model = OnboardingFixture(scenario: .noData, measurementSystem: measurementSystem).makeModel()
        await model.start()
        await model.begin()
        await model.skipHealth()
        return model
    }

    @Test func emptyMeasuresDoNotBlockTheStep() async {
        let model = await modelAtProfileStep()
        #expect(model.profile.heightCm == nil && model.profile.weightKg == nil)
        #expect(model.canContinueFromProfile)
        #expect(model.heightError == nil && model.weightError == nil)
    }

    @Test func aHeightOutOfTheSettingsBoundsBlocksTheStep() async {
        let model = await modelAtProfileStep()
        model.profile.heightCm = 1_780
        #expect(!model.isHeightValid)
        #expect(!model.canContinueFromProfile)
        #expect(model.heightError == "Entre une taille entre 100 et 250 centimètres.")
        await model.continueFromProfile()
        #expect(model.step == .profile)
        model.profile.heightCm = 178
        #expect(model.heightError == nil)
        await model.continueFromProfile()
        #expect(model.step == .goals)
    }

    @Test func theHeightBoundsAreThoseOfTheSettings() async {
        let model = await modelAtProfileStep()
        for (height, valid) in [(99.9, false), (100, true), (250, true), (250.1, false)] {
            model.profile.heightCm = height
            #expect(model.isHeightValid == valid, "\(height) cm")
        }
        #expect(SettingsService.heightRange == HeightLimits.centimeters)
    }

    @Test func aWeightOutOfTheWeighInBoundsBlocksTheStep() async {
        let model = await modelAtProfileStep()
        for (weight, valid) in [(19.9, false), (20, true), (400, true), (400.1, false)] {
            model.profile.weightKg = weight
            #expect(model.isWeightValid == valid, "\(weight) kg")
        }
        model.profile.weightKg = 4_000
        #expect(!model.canContinueFromProfile)
        #expect(model.weightError == "Entre un poids entre 20 et 400 kilos.")
        await model.continueFromProfile()
        #expect(model.step == .profile)
    }

    /// In pounds, the weight is compared in kilograms, and the message bounds are rounded inward: 45 and 881 pounds.
    @Test func inPoundsTheWeightIsCheckedInKilogramsAndTheMessageSpeaksPounds() async {
        let model = await modelAtProfileStep(measurementSystem: .us)
        #expect(model.units.weightUnit == .lb)
        model.profile.weightKg = model.units.kilograms(displayed: 900)
        #expect(!model.isWeightValid)
        #expect(model.weightError == "Entre un poids entre 45 et 881 livres.")
        model.profile.weightKg = model.units.kilograms(displayed: 165)
        #expect(model.isWeightValid)
        #expect(model.weightError == nil)
        await model.continueFromProfile()
        #expect(model.step == .goals)
    }
}
