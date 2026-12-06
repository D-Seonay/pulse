import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// Un dépôt de récupération qui échoue sur demande : le score du jour ne peut alors plus être calculé.
actor SwitchableRecoveryRepository: RecoveryRepository {
    struct Failure: Error {}

    private let inner: any RecoveryRepository
    private var fails = false

    init(_ inner: any RecoveryRepository) {
        self.inner = inner
    }

    func setFails(_ value: Bool) {
        fails = value
    }

    private func check() throws {
        if fails { throw Failure() }
    }

    func dailyRecoveries(from: Date, to: Date) async throws -> [DailyRecovery] {
        try check()
        return try await inner.dailyRecoveries(from: from, to: to)
    }

    func save(_ recovery: DailyRecovery) async throws {
        try check()
        try await inner.save(recovery)
    }

    func checkIns(from: Date, to: Date) async throws -> [CheckIn] {
        try check()
        return try await inner.checkIns(from: from, to: to)
    }

    func save(_ checkIn: CheckIn) async throws {
        try check()
        try await inner.save(checkIn)
    }

    func backfillSleepStages(_ nights: [NightSample]) async throws {
        try check()
        try await inner.backfillSleepStages(nights)
    }
}

/// Ce que l'accueil oublie quand le jour change (#208).
@MainActor
struct TodayModelNewDayTests {
    @Test func checkInAndFeelingStartOverOnANewDay() async {
        let fixture = TodayFixture()
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3]
        model.feeling.selection = [.sleep: 3, .pain: 2]

        fixture.clock.set("2026-11-02T10:00")
        await model.refresh()
        #expect(model.feeling.selection == [.sleep: 3, .pain: 2], "Le même jour, les réponses en cours restent")

        fixture.clock.set("2026-11-03T08:00")
        await model.refresh()
        #expect(model.checkIn.selection.isEmpty)
        #expect(model.feeling.selection.isEmpty, "Le ressenti d'hier ne se retrouve pas coché le lendemain")
    }

    @Test func yesterdaysScoreIsDroppedWhenTodaysCannotBeComputed() async {
        let recovery = SwitchableRecoveryRepository(InMemoryRecoveryRepository(calendar: TodayClock.calendar))
        let fixture = TodayFixture(recovery: recovery)
        let model = fixture.makeModel()
        await model.refresh()
        guard case .scored = model.score else {
            Issue.record("Un score était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(!model.factors.isEmpty)

        await recovery.setFails(true)
        fixture.clock.set("2026-11-03T08:00")
        await model.refresh()

        #expect(model.score == nil, "Le score d'hier ne passe pas pour celui du jour")
        #expect(model.scoreFailed)
        #expect(model.factors.isEmpty && model.marker == nil)
    }

    @Test func todaysScoreStaysWhenALaterReadFails() async {
        let recovery = SwitchableRecoveryRepository(InMemoryRecoveryRepository(calendar: TodayClock.calendar))
        let fixture = TodayFixture(recovery: recovery)
        let model = fixture.makeModel()
        await model.refresh()
        let shown = model.score

        await recovery.setFails(true)
        fixture.clock.set("2026-11-02T09:00")
        await model.refresh()

        #expect(model.score == shown && shown != nil, "Le score du jour reste affiché")
        #expect(model.scoreFailed)
    }
}

/// Le check-in et le ressenti changent le score du jour : l'accueil prévient la racine, qui relit les autres onglets (#207).
@MainActor
struct TodayModelDataChangeTests {
    @MainActor
    final class Counter {
        var calls = 0
    }

    private func model(_ fixture: TodayFixture, counting counter: Counter) -> TodayModel {
        var environment = fixture.environment
        environment.onDataChanged = { counter.calls += 1 }
        return TodayModel(environment: environment)
    }

    @Test func aCheckInTellsTheOtherTabs() async {
        let counter = Counter()
        let model = model(TodayFixture(scenario: .threeNights), counting: counter)
        await model.refresh()
        #expect(counter.calls == 0, "Une lecture ne change rien")

        model.checkIn.selection = [.sleep: 3, .pain: 3]
        await model.submitCheckIn()
        #expect(counter.calls == 0, "Un check-in incomplet n'écrit rien")

        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        await model.submitCheckIn()
        #expect(counter.calls == 1)
    }

    @Test func aFeelingTellsTheOtherTabs() async {
        let counter = Counter()
        let model = model(TodayFixture(), counting: counter)
        await model.refresh()
        #expect(model.canGiveFeeling)

        model.feeling.selection = [.sleep: 2, .pain: 2, .motivation: 2]
        await model.submitFeeling()
        #expect(counter.calls == 1)
    }
}
