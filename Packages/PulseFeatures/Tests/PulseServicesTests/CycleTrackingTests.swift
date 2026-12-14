import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Une source de règles qui compte les demandes et les lectures ; `failsReading` simule un iPhone verrouillé.
actor FakeCycleSource: HealthCycleSource {
    struct Failure: Error {}

    private(set) var requests = 0
    private(set) var reads = 0
    var flowDays: [Date]
    var failsRequest: Bool
    var failsReading = false

    init(flowDays: [Date] = [], failsRequest: Bool = false) {
        self.flowDays = flowDays
        self.failsRequest = failsRequest
    }

    func requestMenstrualFlowAuthorization() async throws {
        requests += 1
        if failsRequest { throw Failure() }
    }

    func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] {
        reads += 1
        if failsReading { throw Failure() }
        return flowDays.filter { $0 >= from && $0 < to }
    }

    func setFailsReading(_ fails: Bool) {
        failsReading = fails
    }
}

/// « Tenir compte de mon cycle » (#243) : coupé par défaut, gardé par appareil, lu à la demande.
struct CycleTrackingTests {
    private let now = TestClock.date("2026-12-08T08:00")

    /// Des règles de 5 jours commencées `ago` jours avant `now`, notées à 9 h.
    private func period(startingDaysAgo ago: Int) -> [Date] {
        let today = TestClock.calendar.startOfDay(for: now)
        return (0..<5).compactMap { TestClock.calendar.date(byAdding: .hour, value: 9 + 24 * ($0 - ago), to: today) }
    }

    private func tracking(_ source: FakeCycleSource, enabled: Bool = false) -> CycleTracking {
        CycleTracking(store: InMemoryCyclePreferenceStore(considersCycle: enabled), source: source, calendar: TestClock.calendar)
    }

    @Test func offByDefaultReadsNothing() async {
        let source = FakeCycleSource(flowDays: period(startingDaysAgo: 20))
        let cycle = tracking(source)
        #expect(!cycle.isEnabled)
        #expect(await cycle.context(at: now) == nil)
        #expect(await cycle.reading(at: now) == nil)
        #expect(await source.reads == 0)
    }

    @Test func enablingAsksForTheMenstrualFlowThenRemembers() async {
        let source = FakeCycleSource(flowDays: period(startingDaysAgo: 20))
        let cycle = tracking(source)
        try? await cycle.enable()
        #expect(await source.requests == 1)
        #expect(cycle.isEnabled)
        #expect(await cycle.context(at: now)?.phase == .luteal)
    }

    @Test func aFailedRequestLeavesTheSettingOff() async {
        let source = FakeCycleSource(failsRequest: true)
        let cycle = tracking(source)
        await #expect(throws: FakeCycleSource.Failure.self) { try await cycle.enable() }
        #expect(!cycle.isEnabled)
    }

    @Test func disablingStopsTheReading() async {
        let source = FakeCycleSource(flowDays: period(startingDaysAgo: 20))
        let cycle = tracking(source, enabled: true)
        cycle.disable()
        #expect(await cycle.context(at: now) == nil)
    }

    @Test func readingsSayWhatWasRead() async {
        let start = TestClock.calendar.startOfDay(for: TestClock.date("2026-11-18T00:00"))
        #expect(await tracking(FakeCycleSource(), enabled: true).reading(at: now) == .noData)
        #expect(await tracking(FakeCycleSource(flowDays: period(startingDaysAgo: 20)), enabled: true).reading(at: now)
            == .lastPeriod(start: start, estimatesPhase: true))
        let old = TestClock.calendar.startOfDay(for: TestClock.date("2026-09-30T00:00"))
        #expect(await tracking(FakeCycleSource(flowDays: period(startingDaysAgo: 69)), enabled: true).reading(at: now)
            == .lastPeriod(start: old, estimatesPhase: false))
        let failing = FakeCycleSource()
        await failing.setFailsReading(true)
        #expect(await tracking(failing, enabled: true).reading(at: now) == .unreadable)
    }

    /// Une passe d'arrière-plan, iPhone verrouillé, ne lit pas Apple Santé : la dernière lecture réussie, gardée en mémoire, sert.
    @Test func aLockedPhoneKeepsTheLastRead() async {
        let source = FakeCycleSource(flowDays: period(startingDaysAgo: 20))
        let cycle = tracking(source, enabled: true)
        #expect(await cycle.context(at: now)?.phase == .luteal)
        await source.setFailsReading(true)
        #expect(await cycle.context(at: now)?.phase == .luteal)
        cycle.disable()
        try? await cycle.enable()
        #expect(await cycle.context(at: now) == nil, "Couper oublie la lecture gardée")
    }

    @Test func userDefaultsStoreKeepsTheSetting() throws {
        let suite = "pulse.tests.cycle.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = UserDefaultsCyclePreferenceStore(suiteName: suite)
        #expect(!store.considersCycle)
        store.setConsidersCycle(true)
        #expect(UserDefaultsCyclePreferenceStore(suiteName: suite).considersCycle)
    }

    /// Le passage du jour lit la phase quand le réglage est allumé, et la rend avec les nuits pour l'écran « Pourquoi ».
    @Test func theDayPassCarriesThePhase() async throws {
        let at = "2026-12-08T08:00"
        let source = FakeCycleSource(flowDays: period(startingDaysAgo: 20))
        let on = RefresherFixture(scenario: .goodNight, at: at, cycle: tracking(source, enabled: true))
        try await on.adopt()
        let refresh = await on.refresher.refresh(origin: .foreground)
        #expect(refresh.cycle?.phase == .luteal)
        #expect(refresh.score != nil)

        let off = RefresherFixture(scenario: .goodNight, at: at, cycle: tracking(source))
        try await off.adopt()
        #expect(await off.refresher.refresh(origin: .foreground).cycle == nil)
    }
}
