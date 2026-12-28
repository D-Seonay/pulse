import Foundation
import PulseDomain
import PulseTestSupport
import Testing

@testable import PulseServices

/// The recap owed after a save: `settled()` during a finish, and the pending recap that survives a relaunch.
@Suite(.timeLimit(.minutes(1)))
struct MixedSessionRecapPendingTests {
    typealias Fix = MixedSessionFixture

    /// After « Terminer » in the last step's window, `current()` is `nil` at once while the session is still being saved;
    /// `settled()` returns only once it is saved.
    @Test func settledWaitsForTheFinishInProgress() async throws {
        let gate = Gate()
        let fixture = Fix(finishGate: gate)
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for _ in 0..<6 { await fixture.advance(after: 200) }
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(2))
        let finishing = Task { await fixture.service.handle(.advance) }
        await gate.waitForArrival()
        #expect(await fixture.service.current() == nil)
        #expect(await fixture.service.recap(sessionID: sessionID, circuit: Fix.circuit) == nil)

        let settling = Task { await fixture.service.settled() }
        await gate.open()
        await settling.value
        #expect(await fixture.service.recap(sessionID: sessionID, circuit: Fix.circuit)?.rows.count == 6)
        await finishing.value
    }

    /// A saved session owes its recap until it is completed, across a relaunch; the recap is rebuilt from its sets.
    @Test func aSavedSessionOwesItsRecapUntilCompleted() async throws {
        let fixture = Fix()
        #expect(await fixture.service.pendingRecap() == nil)
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        await fixture.advance(after: 200)
        await fixture.advance(after: 250)
        await fixture.service.stop(saving: true)
        #expect(fixture.pendingRecaps.load() == sessionID)

        let relaunched = fixture.relaunched(recorder: StubRunWorkoutRecorder())
        let pending = try #require(await relaunched.pendingRecap())
        #expect(pending.sessionID == sessionID)
        #expect(pending.title == Fix.day.name)
        #expect(pending.recap.rows.map(\.seconds) == [200, 250])
        #expect(pending.recap.rows.map(\.position.step.exerciseID) == ["running", "skierg"])
        #expect(pending.recap.rows.first?.position.step.target == .meters(1000))

        await relaunched.completeRecap(sessionID: sessionID, rpe: nil, note: nil)
        #expect(fixture.pendingRecaps.load() == nil)
        #expect(await relaunched.pendingRecap() == nil)
    }

    /// The pending recap is recorded before the draft is cleared: a process killed between the two writes never loses
    /// the recap of a saved session.
    @Test func thePendingRecapIsRecordedBeforeTheDraftIsCleared() async throws {
        let fixture = Fix()
        let pendingRecaps = fixture.pendingRecaps
        await fixture.drafts.probeOnClear { pendingRecaps.load() }
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        await fixture.advance(after: 200)
        await fixture.service.stop(saving: true)
        #expect(await fixture.drafts.probedAtClear == [sessionID])
    }

    /// A dropped session owes nothing; a pending recap whose session was deleted is forgotten.
    @Test func nothingIsOwedForADropOrADeletedSession() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 200)
        await fixture.service.stop(saving: false)
        #expect(fixture.pendingRecaps.load() == nil)

        fixture.pendingRecaps.save(UUID())
        #expect(await fixture.service.pendingRecap() == nil)
        #expect(fixture.pendingRecaps.load() == nil)
    }

    /// Rebuilt without its circuit, the totals are only compared when both sessions saved the same number of steps.
    @Test func aRecapWithoutItsCircuitComparesTotalsOnlyForTheSameSteps() {
        let date = Fix.start
        func session(_ durations: [Int]) -> WorkoutSession {
            let sets = durations.enumerated().map { order, seconds in
                WorkoutSet(order: order, exercise: .content(id: order.isMultiple(of: 2) ? "running" : "skierg"),
                           exerciseName: "", setType: .working, durationSeconds: seconds, distanceMeters: 1000)
            }
            return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "", sets: sets,
                                  createdAt: date, updatedAt: date)
        }
        let same = MixedRecap.make(session: session([200, 250]), previous: session([210, 240]))
        #expect(same.rows.map(\.deltaSeconds) == [-10, 10])
        #expect(same.totalDeltaSeconds == 0)
        let longer = MixedRecap.make(session: session([200, 250]), previous: session([210, 240, 300]))
        #expect(longer.rows.map(\.deltaSeconds) == [-10, 10])
        #expect(longer.totalDeltaSeconds == nil)
    }
}
