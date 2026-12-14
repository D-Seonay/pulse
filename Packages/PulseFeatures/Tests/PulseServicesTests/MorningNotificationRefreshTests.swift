import Foundation
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// La notification du matin n'annonce pas tout de suite un score partiel (#199) : elle est planifiée pour plus tard, remplacée
/// quand le sommeil arrive, et ne sonne qu'une fois.
struct MorningNotificationRefreshTests {
    private let nineOClock = TestClock.date("2026-11-02T09:00")

    /// `sleep` : ce que la montre livre de la dernière nuit, `.withheld` tant qu'elle n'a rien livré.
    private func fixture(at start: String, sleep: WithheldSleepSource.Delivery = .withheld) -> (RefresherFixture, WithheldSleepSource) {
        let scenario = ScenarioHealthSource(scenario: .badNight, now: TestClock.date(start), calendar: TestClock.calendar)
        let source = WithheldSleepSource(inner: scenario, night: TestClock.date("2026-11-01T18:00"), delivery: sleep)
        return (RefresherFixture(scenario: .badNight, at: start, nightSource: source), source)
    }

    /// D'abord la VFC et la FC de repos seules, puis la nuit complète : le score partiel est planifié pour 9 h sans sonner, le
    /// score complet le remplace par une notification immédiate, et les passes suivantes se taisent.
    @Test func aPartialScoreIsPlannedThenReplacedByTheCompleteOne() async throws {
        let (fixture, source) = fixture(at: "2026-11-02T06:40")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        let partial = try #require(try await fixture.score(on: "2026-11-02T00:00"))
        #expect(partial.missingFactors == [.sleep] && !partial.isEstimated && partial.asleepMinutes == nil)
        #expect(await fixture.notifications.fireDates == [nineOClock], "Planifiée pour 9 h, pas envoyée")
        #expect(fixture.activity.lastNotifiedDay() == nil)
        #expect(fixture.activity.pendingMorningScoreDate() == nineOClock)

        source.deliver(.complete)
        fixture.clock.set("2026-11-02T07:10")
        _ = await fixture.refresher.refresh(origin: .background)
        let complete = try #require(try await fixture.score(on: "2026-11-02T00:00"))
        #expect(complete.missingFactors.isEmpty)
        let announced = await fixture.notifications.scheduled
        #expect(await fixture.notifications.fireDates == [nineOClock, nil], "Remplacée par un envoi immédiat")
        #expect(announced.last?.body.hasPrefix("\(Int(complete.score)) · ") == true)
        #expect(fixture.activity.lastNotifiedDay() == TestClock.date("2026-11-02T00:00"))

        for later in ["2026-11-02T07:40", "2026-11-02T09:10"] {
            fixture.clock.set(later)
            _ = await fixture.refresher.refresh(origin: .background)
        }
        #expect(await fixture.notifications.scheduled == announced, "Jamais deux fois le même jour")
    }

    /// Scénario A : montre non portée la nuit, mesures livrées à 7 h 30, plus rien ensuite. La notification planifiée sonne à
    /// 9 h sans autre passe ; une passe après 9 h, même avec un sommeil arrivé tard, ne fait rien sonner de plus.
    @Test func withoutSleepThePlannedNotificationRingsOnce() async throws {
        let (fixture, source) = fixture(at: "2026-11-02T07:30")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.fireDates == [nineOClock])

        source.deliver(.complete)
        fixture.clock.set("2026-11-02T09:20")
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.fireDates == [nineOClock], "Elle a sonné à 9 h : rien de plus")
    }

    /// Aucune passe avant 9 h : la première, entre 9 h et le plafond, annonce le score partiel tout de suite.
    @Test func aFirstPassInTheLastHourAnnouncesNow() async throws {
        let (fixture, _) = fixture(at: "2026-11-02T09:05")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.fireDates == [nil])
    }

    /// Scénario B : montre remise au poignet en fin de nuit, 2 h 40 de sommeil enregistrées (de quoi lire une VFC). La nuit est
    /// incomplète (#197), le sommeil ne viendra pas : le score part tout de suite, une seule fois.
    @Test func anIncompleteNightIsAnnouncedAtOnce() async throws {
        let (fixture, _) = fixture(at: "2026-11-02T07:00", sleep: .minutes(160))
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        let scored = try #require(try await fixture.score(on: "2026-11-02T00:00"))
        #expect(scored.missingFactors == [.sleep] && scored.asleepMinutes == 160)
        #expect(await fixture.notifications.fireDates == [nil])
        #expect(fixture.activity.lastNotifiedDay() == TestClock.date("2026-11-02T00:00"))

        fixture.clock.set("2026-11-02T09:10")
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.scheduled.count == 1)
    }

    /// L'app ouverte avant l'heure planifiée : la notification en attente est retirée, et plus rien ne part ce matin-là.
    @Test func openingTheAppCancelsThePlannedNotification() async throws {
        let (fixture, source) = fixture(at: "2026-11-02T07:00")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.fireDates == [nineOClock])

        fixture.clock.set("2026-11-02T07:20")
        _ = await fixture.refresher.refresh(origin: .foreground)
        #expect(await fixture.notifications.cancelCount == 1)

        source.deliver(.complete)
        fixture.clock.set("2026-11-02T07:40")
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.fireDates == [nineOClock], "Le score a été vu dans l'app : rien ne sonne")
    }
}

/// Une source Apple Santé qui retient le sommeil de la dernière nuit (les plages qui commencent à `night` ou après) tant que la
/// montre ne l'a pas livré, ou n'en livre que les premières minutes. Chaque lecture est complète : les ancres ne comptent pas ici.
final class WithheldSleepSource: HealthSampleSource {
    enum Delivery: Sendable {
        case withheld, complete
        /// Une seule plage endormie de cette durée, finie à 7 h : la montre remise au poignet à l'aube.
        case minutes(Int)
    }

    private let inner: ScenarioHealthSource
    private let night: Date
    private let delivery: Mutex<Delivery>

    init(inner: ScenarioHealthSource, night: Date, delivery: Delivery) {
        self.inner = inner
        self.night = night
        self.delivery = Mutex(delivery)
    }

    func deliver(_ delivery: Delivery) {
        self.delivery.withLock { $0 = delivery }
    }

    func requestAuthorization() async throws {}

    func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        var changes = try await inner.changes(of: signal, since: nil, from: start)
        guard signal == .sleep else { return changes }
        switch delivery.withLock({ $0 }) {
        case .complete: break
        case .withheld: changes.added.removeAll { $0.start >= night }
        case .minutes(let minutes):
            changes.added.removeAll { $0.start >= night }
            let wake = night.addingTimeInterval(13 * 3_600)
            changes.added.append(CachedHealthSample(kind: .sleep, start: wake.addingTimeInterval(-Double(minutes) * 60), end: wake,
                                                    sleepStage: .core, healthKitUUID: "partial-night", fetchedAt: wake))
        }
        return changes
    }

    func profileHints() async throws -> HealthProfileHints {
        try await inner.profileHints()
    }
}
