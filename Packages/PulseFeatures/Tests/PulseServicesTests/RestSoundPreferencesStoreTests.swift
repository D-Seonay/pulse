import Foundation
import Testing

@testable import PulseServices

struct RestSoundPreferencesStoreTests {
    @Test func restEndSoundIsOnAndBeepsOffUntilChanged() throws {
        let suiteName = "pulse.tests.restSounds.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsRestSoundPreferencesStore(suiteName: suiteName)
        #expect(store.restEndSound)
        #expect(!store.countdownBeeps)
        store.setRestEndSound(false)
        store.setCountdownBeeps(true)
        let reread = UserDefaultsRestSoundPreferencesStore(suiteName: suiteName)
        #expect(!reread.restEndSound)
        #expect(reread.countdownBeeps)
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        #expect(defaults.object(forKey: "pulse.rest.endSound") as? Bool == false)
        #expect(defaults.object(forKey: "pulse.rest.countdownBeeps") as? Bool == true)
    }

    @Test func inMemoryStoreHasTheSameDefaults() {
        let store = InMemoryRestSoundPreferencesStore()
        #expect(store.restEndSound)
        #expect(!store.countdownBeeps)
        store.setRestEndSound(false)
        store.setCountdownBeeps(true)
        #expect(!store.restEndSound)
        #expect(store.countdownBeeps)
    }

    @Test func recordSoundIsOnUntilChanged() throws {
        let suiteName = "pulse.tests.recordSound.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsRestSoundPreferencesStore(suiteName: suiteName)
        #expect(store.recordSound)
        store.setRecordSound(false)
        #expect(!UserDefaultsRestSoundPreferencesStore(suiteName: suiteName).recordSound)
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        #expect(defaults.object(forKey: "pulse.session.recordSound") as? Bool == false)

        let memory = InMemoryRestSoundPreferencesStore()
        #expect(memory.recordSound)
        memory.setRecordSound(false)
        #expect(!memory.recordSound)
    }

    /// La notification de fin de repos lit son son à la racine du paquet de l'app, par son nom de fichier.
    @Test func soundFilesAreCafFiles() {
        #expect(PulseSound.restEnd.fileName == "pulse-rest-end.caf")
        #expect(PulseSound.restTick.fileName == "pulse-rest-tick.caf")
        #expect(PulseSound.record.fileName == "pulse-record.caf")
    }
}
