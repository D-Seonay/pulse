import Foundation
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// The morning notification does not announce a partial score right away (#199): it is planned for later, replaced when
/// sleep arrives, and rings only once.
struct MorningNotificationRefreshTests {
    private let nineOClock = TestClock.date("2026-11-02T09:00")

    /// `sleep`: what the watch delivers of the last night, `.withheld` as long as it has delivered nothing.
    private func fixture(at start: String, sleep: WithheldSleepSource.Delivery = .withheld) -> (RefresherFixture, WithheldSleepSource) {
        let scenario = ScenarioHealthSource(scenario: .badNight, now: TestClock.date(start), calendar: TestClock.calendar)
        let source = WithheldSleepSource(inner: scenario, night: TestClock.date("2026-11-01T18:00"), delivery: sleep)
        return (RefresherFixture(scenario: .badNight, at: start, nightSource: source), source)
    }

    /// First HRV and resting heart rate alone, then the complete night: the partial score is planned for 09:00 without ringing,
    /// the complete score replaces it with an immediate notification, and later passes stay silent.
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

    /// Scenario A: watch not worn at night, measurements delivered at 07:30, nothing after that. The planned notification rings
    /// at 09:00 with no other pass; a pass after 09:00, even with sleep arriving late, rings nothing more.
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

    /// No pass before 09:00: the first one, between 09:00 and the ceiling, announces the partial score right away.
    @Test func aFirstPassInTheLastHourAnnouncesNow() async throws {
        let (fixture, _) = fixture(at: "2026-11-02T09:05")
        try await fixture.adopt()

        _ = await fixture.refresher.refresh(origin: .background)
        _ = await fixture.refresher.refresh(origin: .background)
        #expect(await fixture.notifications.fireDates == [nil])
    }

    /// Scenario B: watch put back on the wrist at the end of the night, 2h40 of sleep recorded (enough to read an HRV). The night
    /// is incomplete (#197), sleep will not come: the score goes out right away, once.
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

    /// App opened before the planned time: the pending notification is removed, and nothing else goes out that morning.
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

/// An Apple Health source that withholds the last night's sleep (ranges that start at `night` or after) until the watch has
/// delivered it, or delivers only its first minutes. Each read is complete: anchors do not matter here.
final class WithheldSleepSource: HealthSampleSource {
    enum Delivery: Sendable {
        case withheld, complete
        /// A single asleep range of this duration, ending at 07:00: the watch put back on the wrist at dawn.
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
