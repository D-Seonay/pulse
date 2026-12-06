import Foundation
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// La notification du matin n'annonce pas un score partiel (#199) : elle attend le sommeil de la nuit, et ne sonne qu'une fois.
struct MorningNotificationRefreshTests {
    private func fixture(at start: String, sleepArrived: Bool = false) -> (RefresherFixture, WithheldSleepSource) {
        let scenario = ScenarioHealthSource(scenario: .badNight, now: TestClock.date(start), calendar: TestClock.calendar)
        let source = WithheldSleepSource(inner: scenario, night: TestClock.date("2026-11-01T18:00"), arrived: sleepArrived)
        return (RefresherFixture(scenario: .badNight, at: start, nightSource: source), source)
    }

    /// D'abord la VFC et la FC de repos seules (la montre n'a pas encore livré le sommeil), puis la nuit complète : rien ne
    /// sonne sur le score partiel, une seule notification part, avec le score complet, et les passes suivantes se taisent.
    @Test func aPartialScoreThenACompleteOneNotifiesOnceWithTheCompleteScore() async throws {
        let (fixture, source) = fixture(at: "2026-11-02T06:40")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        let partial = try #require(try await fixture.score(on: "2026-11-02T00:00"))
        #expect(partial.missingFactors == [.sleep] && !partial.isEstimated)
        #expect(await fixture.notifications.scheduled.isEmpty, "Le score partiel n'est pas annoncé")
        #expect(fixture.activity.lastNotifiedDay() == nil)

        source.deliverSleep()
        fixture.clock.set("2026-11-02T07:10")
        _ = await fixture.refresher.refresh(origin: .background)
        let complete = try #require(try await fixture.score(on: "2026-11-02T00:00"))
        #expect(complete.missingFactors.isEmpty)
        let announced = await fixture.notifications.scheduled
        #expect(announced.count == 1)
        #expect(announced.first?.body.hasPrefix("\(Int(complete.score)) · ") == true)

        fixture.clock.set("2026-11-02T07:40")
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.scheduled == announced, "Jamais deux fois le même jour")
    }

    /// Le sommeil n'arrive jamais (montre posée la nuit) : le score partiel est annoncé dans la dernière heure, une seule fois.
    @Test func withoutSleepThePartialScoreIsAnnouncedInTheLastHour() async throws {
        let (fixture, _) = fixture(at: "2026-11-02T08:30")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.scheduled.isEmpty)

        fixture.clock.set("2026-11-02T09:05")
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.scheduled.count == 1)

        fixture.clock.set("2026-11-02T09:30")
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.scheduled.count == 1)
    }
}

/// Une source Apple Santé qui retient le sommeil de la dernière nuit (les plages qui commencent à `night` ou après) tant que la
/// montre ne l'a pas livré. Chaque lecture est complète : les ancres ne comptent pas ici.
final class WithheldSleepSource: HealthSampleSource {
    private let inner: ScenarioHealthSource
    private let night: Date
    private let arrived: Mutex<Bool>

    init(inner: ScenarioHealthSource, night: Date, arrived: Bool) {
        self.inner = inner
        self.night = night
        self.arrived = Mutex(arrived)
    }

    func deliverSleep() {
        arrived.withLock { $0 = true }
    }

    func requestAuthorization() async throws {}

    func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        var changes = try await inner.changes(of: signal, since: nil, from: start)
        if !arrived.withLock({ $0 }) {
            changes.added.removeAll { $0.kind == .sleep && $0.start >= night }
        }
        return changes
    }

    func profileHints() async throws -> HealthProfileHints {
        try await inner.profileHints()
    }
}
