import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// The run's workout is never written twice to Apple Health, even when HealthKit holds it to write it when the iPhone is
/// unlocked.
@Suite(.timeLimit(.minutes(1)))
struct RunHealthWriteTests {
    private func trace(meters: Double) -> [RunTrackPoint] {
        RunTraceFactory.clean(meters: meters, speed: 3, start: RunSessionFixture.start)
    }

    /// iPhone locked at the end: HealthKit holds the session's workout, the fallback does not write it a second time.
    @Test func deferredFinishIsNotWrittenAgainByTheFallback() async throws {
        let fixture = RunSessionFixture(recorder: StubRunWorkoutRecorder(defersWrite: true))
        let snapshot = try await fixture.service.start(.free())
        await fixture.push(Array(trace(meters: 300)[1...]))
        let recap = try await fixture.service.finish()
        #expect(await fixture.recorder.deferred.count == 1)
        #expect(await fixture.recorder.saved.isEmpty)
        #expect(await fixture.recorder.finished.isEmpty)
        #expect(recap.session.healthKitUUID == nil)
        #expect(try await fixture.workouts.session(id: snapshot.sessionID) != nil)
        #expect(try await fixture.drafts.load() == nil)
    }

    /// The run whose workout was written on unlock, with no known identifier: deleting it looks it up by
    /// the run's identifier to delete it as well.
    @Test func deletingADeferredRunRemovesItsWorkoutByRunID() async throws {
        let fixture = RunSessionFixture(recorder: StubRunWorkoutRecorder(defersWrite: true))
        let snapshot = try await fixture.service.start(.free())
        await fixture.push(Array(trace(meters: 300)[1...]))
        _ = try await fixture.service.finish()
        try await fixture.service.deleteRun(sessionID: snapshot.sessionID)
        #expect(await fixture.recorder.deletedRunWorkouts == [snapshot.sessionID])
        #expect(await fixture.recorder.deferred.isEmpty)
        #expect(await fixture.recorder.deletedWorkouts.isEmpty)
    }

    /// End left to HealthKit, then saving in Pulse fails: the recovery's « Enregistrer » writes nothing to Health.
    @Test func deferredFinishIsRememberedForTheRecovery() async throws {
        let workouts = CountingWorkoutRepository(failingAtSave: 1)
        let fixture = RunSessionFixture(recorder: StubRunWorkoutRecorder(defersWrite: true), workouts: workouts)
        let snapshot = try await fixture.service.start(.free())
        await fixture.push(Array(trace(meters: 300)[1...]))
        await #expect(throws: CountingWorkoutRepository.Failure.interrupted) { try await fixture.service.finish() }
        let draft = try #require(try await fixture.drafts.load())
        #expect(draft.healthWriteDeferred)
        #expect(draft.healthKitUUID == nil)

        let recorder = StubRunWorkoutRecorder()
        let recap = try await fixture.relaunched(recorder: recorder).saveInterrupted()
        #expect(await recorder.saved.isEmpty)
        #expect(recap.session.id == snapshot.sessionID)
        #expect(recap.session.healthKitUUID == nil)
    }

    /// A draft of a run whose workout is already waiting for unlock: nothing is written again.
    @Test func interruptedRunWithADeferredWriteIsNotWrittenAgain() async throws {
        var draft = RunSessionFixture.interruptedDraft(meters: 1_000)
        draft.healthWriteDeferred = true
        let fixture = RunSessionFixture(draft: draft)
        let recap = try await fixture.service.saveInterrupted()
        #expect(await fixture.recorder.saved.isEmpty)
        #expect(recap.session.healthKitUUID == nil)
        #expect(try await fixture.drafts.load() == nil)
    }

    /// The workout of an interrupted run is written, then saving in Pulse fails: the new attempt reuses it.
    @Test func interruptedRunKeepsItsWorkoutAcrossAFailedSave() async throws {
        let draft = RunSessionFixture.interruptedDraft(meters: 1_000)
        let workouts = CountingWorkoutRepository(failingAtSave: 1)
        let fixture = RunSessionFixture(draft: draft, workouts: workouts)
        await #expect(throws: CountingWorkoutRepository.Failure.interrupted) { try await fixture.service.saveInterrupted() }
        let kept = try #require(try await fixture.drafts.load()?.healthKitUUID)

        let recap = try await fixture.service.saveInterrupted()
        #expect(await fixture.recorder.saved.count == 1)
        #expect(recap.session.healthKitUUID == kept.uuidString)
    }

    /// An end during a pause whose saving fails: the draft kept for recovery is the original one, with its pause
    /// still open, and carries only the written workout in addition.
    @Test func failedFinishKeepsTheOriginalDraft() async throws {
        let workouts = CountingWorkoutRepository(failingAtSave: 1)
        let fixture = RunSessionFixture(workouts: workouts)
        _ = try await fixture.service.start(.free())
        await fixture.push(Array(trace(meters: 300)[1...]))
        await fixture.service.pause()
        let original = try #require(await fixture.drafts.load())
        fixture.advance(minutes: 5)
        await #expect(throws: CountingWorkoutRepository.Failure.interrupted) { try await fixture.service.finish() }
        let stored = try #require(try await fixture.drafts.load())
        #expect(stored.pauses == original.pauses)
        #expect(stored.pauses.last?.end == nil)
        #expect(stored.points == original.points)
        #expect(stored.healthKitUUID != nil)
    }

    /// A pause left open after the last movement: the new attempt keeps the original draft, not its pauses bounded to
    /// the end, and finds the end and distance of the workout written in Health.
    @Test func retriedInterruptedSaveKeepsTheOriginalDraft() async throws {
        var draft = RunSessionFixture.interruptedDraft(meters: 1_000)
        let last = try #require(draft.points.last?.timestamp)
        draft.pauses = [RunPause(start: last.addingTimeInterval(60))]
        draft.updatedAt = last.addingTimeInterval(60)
        let workouts = CountingWorkoutRepository(failingAtSave: 1)
        let fixture = RunSessionFixture(draft: draft, workouts: workouts)
        await #expect(throws: CountingWorkoutRepository.Failure.interrupted) { try await fixture.service.saveInterrupted() }
        let stored = try #require(try await fixture.drafts.load())
        #expect(stored.pauses == draft.pauses)
        #expect(stored.points == draft.points)
        #expect(stored.healthKitUUID != nil)

        let recap = try await fixture.service.saveInterrupted()
        let written = try #require(await fixture.recorder.saved.values.first)
        #expect(await fixture.recorder.saved.count == 1)
        #expect(recap.session.endedAt == written.end)
        #expect(recap.session.distanceMeters == written.distanceMeters)
    }
}
