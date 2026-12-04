@testable import ProfileFeature
import PulseServices
import Testing

// « Son de fin de repos » et « Bips 3-2-1 » (#186) : des réglages par appareil, écrits dans leur magasin.
extension SettingsModelTests {
    @Test func restSoundTogglesWriteThePreferences() async throws {
        _ = try await storeProfile()
        let store = InMemoryRestSoundPreferencesStore(restEndSound: false, countdownBeeps: true)
        let model = SettingsModel(environment: environment(restSounds: store)) { _ in }
        #expect(model.restEndSound && !model.countdownBeeps)

        await model.load()
        #expect(!model.restEndSound && model.countdownBeeps)

        model.setRestEndSound(true)
        model.setCountdownBeeps(false)
        #expect(model.restEndSound && store.restEndSound)
        #expect(!model.countdownBeeps && !store.countdownBeeps)
    }
}
