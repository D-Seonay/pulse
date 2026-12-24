import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Testing

/// « Connecter Apple Santé » in the Apple Health section of Settings.
extension SettingsModelTests {
    /// An Apple Health source that counts the access requests.
    private actor CountingHealthSource: HealthSampleSource {
        private(set) var requests = 0

        func requestAuthorization() async throws {
            requests += 1
        }

        func profileHints() async throws -> HealthProfileHints { HealthProfileHints() }

        func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
            throw UnavailableHealthSource.Failure.unavailable
        }
    }

    @Test func connectHealthIsOfferedUntilTheRequestIsMade() async throws {
        _ = try await storeProfile()
        let once = InMemoryOnceLog()
        let source = CountingHealthSource()
        let ran = ProfileTestClock.date(2026, 11, 20, hour: 11)
        let night = sample(.sleep, start: ProfileTestClock.date(2026, 11, 19, hour: 23),
                           end: ProfileTestClock.date(2026, 11, 20, hour: 7), fetchedAt: ran)
        let cache = cache
        let access = HealthAccess(source: source, cache: cache, once: once)
        let model = SettingsModel(environment: environment(refreshHealth: { try? await cache.insert([night]) },
                                                           healthAccess: access)) { _ in }
        // Before the read, the screen wrongly offers nothing.
        #expect(model.healthAccessRequested)
        await model.load()
        #expect(!model.healthAccessRequested)

        await model.connectHealth()

        #expect(await source.requests == 1)
        #expect(once.hasHappened(.healthAccessRequest))
        #expect(model.healthAccessRequested && !model.isConnectingHealth && model.errorMessage == nil)
        // The day's run happened, as on returning to the foreground: the reread state shows the night it just read.
        #expect(model.health?.lastRead == ran)
    }

    @Test func aFailedHealthRequestSaysSoAndKeepsTheOffer() async throws {
        _ = try await storeProfile()
        let once = InMemoryOnceLog()
        let access = HealthAccess(source: UnavailableHealthSource(), cache: cache, once: once)
        let model = SettingsModel(environment: environment(healthAccess: access)) { _ in }
        await model.load()

        await model.connectHealth()

        #expect(model.errorMessage == "Pulse n'a pas pu accéder à Apple Santé.")
        #expect(!model.healthAccessRequested && !model.isConnectingHealth)
        #expect(!once.hasHappened(.healthAccessRequest))
    }

    /// The request already made (at onboarding, or proven by data read), or no access service: the section footer
    /// points to Health → Sharing, without a button.
    @Test func noOfferOnceTheRequestWasMade() async throws {
        _ = try await storeProfile()
        let remembered = InMemoryOnceLog([.healthAccessRequest])
        let asked = SettingsModel(environment: environment(
            healthAccess: HealthAccess(source: CountingHealthSource(), cache: cache, once: remembered))) { _ in }
        await asked.load()
        #expect(asked.healthAccessRequested)

        let plain = SettingsModel(environment: environment()) { _ in }
        await plain.load()
        #expect(plain.healthAccessRequested)
    }
}
