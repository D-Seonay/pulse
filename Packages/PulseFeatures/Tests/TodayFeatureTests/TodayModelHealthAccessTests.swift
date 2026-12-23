import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// « Connecter Apple Santé » on the check-in banner, for whoever passed the Apple Health step of onboarding.
@MainActor
struct TodayModelHealthAccessTests {
    /// Apple Health as long as Pulse has not asked for access: nothing can be read. Once the request is made, the scenario answers.
    private actor LockedHealthSource: HealthSampleSource {
        private let inner: any HealthSampleSource
        private(set) var requests = 0

        init(_ inner: any HealthSampleSource) {
            self.inner = inner
        }

        func requestAuthorization() async throws {
            requests += 1
        }

        func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
            guard requests > 0 else { throw UnavailableHealthSource.Failure.unavailable }
            return try await inner.changes(of: signal, since: anchor, from: start)
        }

        func profileHints() async throws -> HealthProfileHints {
            try await inner.profileHints()
        }
    }

    private func needsCheckIn(_ model: TodayModel) -> Bool {
        if case .needsCheckIn = model.score { return true }
        Issue.record("Un check-in était attendu, obtenu \(String(describing: model.score))")
        return false
    }

    @Test func connectingHealthFromTheCheckInBringsAMeasuredScore() async throws {
        let scenario = ScenarioHealthSource(scenario: .goodNight, now: TodayClock.date("2026-11-02T08:00"),
                                            calendar: TodayClock.calendar)
        let locked = LockedHealthSource(scenario)
        let fixture = TodayFixture(health: locked)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard needsCheckIn(model) else { return }
        // Access was never requested: the banner offers to connect Apple Health instead of talking about a watch.
        #expect(!model.healthAccessRequested)

        await model.connectHealth()
        #expect(await locked.requests == 1)
        #expect(fixture.once.hasHappened(.healthAccessRequest))
        #expect(model.healthAccessRequested && model.healthAccessError == nil && !model.isConnectingHealth)
        // Today re-read itself as on returning to the foreground: the measured score replaces the check-in, without restarting the app.
        guard case .scored(let recovery) = model.score else {
            Issue.record("Un score mesuré était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(!recovery.isEstimated)
    }

    @Test func theWatchBannerStaysOnceAccessWasRequested() async throws {
        let fixture = TodayFixture(scenario: .noData)
        fixture.once.record(.healthAccessRequest)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard needsCheckIn(model) else { return }
        #expect(model.healthAccessRequested)
    }

    /// An install from before this setting, with nights already read: the request was made, the banner talks about a watch.
    @Test func nightsAlreadyReadCountAsARequest() async throws {
        let fixture = TodayFixture(scenario: .threeNights)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard needsCheckIn(model) else { return }
        #expect(model.healthAccessRequested)
        #expect(fixture.once.hasHappened(.healthAccessRequest))
    }

    @Test func aFailedRequestSaysSoAndKeepsTheOffer() async throws {
        let fixture = TodayFixture(scenario: .noData)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard needsCheckIn(model) else { return }
        #expect(!model.healthAccessRequested)
        await fixture.source.setFails(true)
        await model.connectHealth()
        #expect(model.healthAccessError == "Pulse n'a pas pu accéder à Apple Santé.")
        #expect(!model.healthAccessRequested && !model.isConnectingHealth)
        #expect(!fixture.once.hasHappened(.healthAccessRequest))
        // A new attempt that succeeds clears the message.
        await fixture.source.setFails(false)
        await model.connectHealth()
        #expect(model.healthAccessError == nil && model.healthAccessRequested)
    }
}
