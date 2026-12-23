import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// A flag that the test tasks raise when they are done.
@MainActor
private final class Flag {
    var isSet = false
}

/// The model's concurrency guards, checked by their effect: fakes count the calls and suspend the reads or the writes,
/// so that the overlap is certain and not down to a scheduling accident.
@MainActor
struct TodayModelConcurrencyTests {
    private static func scenarioSource(_ scenario: HealthScenario) -> ScenarioHealthSource {
        ScenarioHealthSource(scenario: scenario, now: TodayClock.date("2026-11-02T08:00"), calendar: TodayClock.calendar)
    }

    private static func recoveries() -> CountingRecoveryRepository {
        CountingRecoveryRepository(InMemoryRecoveryRepository(calendar: TodayClock.calendar))
    }

    /// Lets the `second` task run until it has finished, or until it has reached the fake (`reached`).
    private func letSecondCallRun(done: Flag, reached: () async -> Bool) async {
        while !done.isSet, !(await reached()) {
            await Task.yield()
        }
    }

    /// Two refreshes never read at the same time; the second one, which arrived during the first (a session deleted during an
    /// Apple Health read), is not lost: a re-read follows it, only one (#207).
    @Test func overlappingRefreshesNeverReadTogetherAndRereadOnce() async {
        let source = CountingHealthSource(Self.scenarioSource(.goodNight))
        let gate = Gate()
        await source.hold(at: gate)
        let model = TodayFixture(health: source).makeModel()

        let first = Task { await model.refresh() }
        await gate.waitForArrival()
        #expect(model.isLoading)
        let secondDone = Flag()
        let second = Task {
            await model.refresh()
            secondDone.isSet = true
        }
        await letSecondCallRun(done: secondDone) { await source.nightReads > 1 }
        #expect(secondDone.isSet, "L'appel pendant la lecture rend la main tout de suite")
        #expect(await source.nightReads == 1, "Aucune lecture en parallèle")
        let third = Task { await model.refresh() }
        await third.value
        await gate.open()
        await first.value
        await second.value

        #expect(await source.nightReads == 2, "Une seule relecture, après la première")
        #expect(!model.isLoading)
        guard case .scored = model.score else {
            Issue.record("Un score était attendu, obtenu \(String(describing: model.score))")
            return
        }
    }

    @Test func overlappingCheckInsSaveOnce() async {
        let recovery = Self.recoveries()
        let fixture = TodayFixture(scenario: .threeNights, recovery: recovery)
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        let gate = Gate()
        await recovery.holdCheckInSaves(at: gate)

        let first = Task { await model.submitCheckIn() }
        await gate.waitForArrival()
        let secondDone = Flag()
        let second = Task {
            await model.submitCheckIn()
            secondDone.isSet = true
        }
        await letSecondCallRun(done: secondDone) { await recovery.checkInSaves > 1 }
        await gate.open()
        await first.value
        await second.value

        #expect(await recovery.checkInSaves == 1)
        guard case .scored(let estimated) = model.score else {
            Issue.record("Un score estimé était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(estimated.isEstimated)
    }

    /// A check-in sent during a refresh waits for it to finish, and Today ends on the estimated score.
    /// The refresher serializes its operations: the refresh returns its « check-in à faire » before the check-in
    /// starts. So this test does not cover the model's guard (`scoreEpoch`): it can no longer discard a stale read,
    /// and stays as a defense (it can harmlessly discard a result newer than the score written).
    @Test func checkInSubmittedDuringARefreshEndsOnTheEstimate() async {
        let recovery = Self.recoveries()
        let fixture = TodayFixture(scenario: .threeNights, recovery: recovery)
        let model = fixture.makeModel()
        await model.refresh()
        guard case .needsCheckIn = model.score else {
            Issue.record("Un check-in était attendu, obtenu \(String(describing: model.score))")
            return
        }

        // The refresh is suspended in the refresher, on the read of today's score. The check-in started during that
        // time goes behind it in the queue, then records the estimate.
        let gate = Gate()
        await recovery.holdNextRead(at: gate)
        let staleRefresh = Task { await model.refresh() }
        await gate.waitForArrival()

        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        let checkIn = Task { await model.submitCheckIn() }
        await gate.open()
        await staleRefresh.value
        await checkIn.value

        guard case .scored(let estimated) = model.score else {
            Issue.record("Le score estimé devait rester affiché, obtenu \(String(describing: model.score))")
            return
        }
        #expect(estimated.isEstimated)
        #expect(model.marker == "Estimé")
    }
}
