import Foundation
import PulseDomain
import PulseTestSupport
import Testing

@testable import PulseServices

/// The last « Étape suivante » stops the clock at the tap but saves only once « Annuler » expires: an undo in that window
/// puts the last step back, « Terminer » or leaving the screen saves at once, and a session is never saved twice.
@Suite(.timeLimit(.minutes(1)))
struct MixedSessionFinishWindowTests {
    typealias Fix = MixedSessionFixture

    /// A started session with its six steps tapped, 200 s each; returns its id and the date of the last tap.
    private func allStepsDone(_ fixture: Fix) async throws -> (UUID, Date) {
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for _ in 0..<6 { await fixture.advance(after: 200) }
        return (sessionID, fixture.clock.now)
    }

    @Test func theLastStepStopsTheClockAndSavesOnceUndoExpires() async throws {
        let fixture = Fix()
        let (sessionID, tap) = try await allStepsDone(fixture)
        let snapshot = try #require(await fixture.service.current())
        #expect(snapshot.progress.currentIndex == nil && snapshot.progress.totalSeconds == 1_200 && snapshot.canUndo)
        #expect(try await fixture.drafts.load()?.stepEnds.count == 6)
        #expect(try await fixture.workouts.session(id: sessionID) == nil)
        // The last tap announces nothing: there is no next step.
        #expect(await fixture.announcer.announcements.last == "Wall balls, 100 répétitions")
        let state = try #require(await fixture.activity.states.last)
        #expect(state.isFinished && !state.isPaused && state.stepNumber == 6 && state.nextTitle == nil)
        #expect(state.totalTimerStart == nil && state.stepTimerStart == nil)
        #expect(state.frozenTotalSeconds == 1_200 && state.frozenStepSeconds == 200)

        // The clock stays stopped, and a pause changes nothing.
        await fixture.tick(after: 4)
        await fixture.service.pause()
        #expect(await fixture.service.current()?.progress.totalSeconds == 1_200)
        #expect(await fixture.service.current()?.draft.pauses.isEmpty == true)
        #expect(try await fixture.workouts.session(id: sessionID) == nil)

        await fixture.tick(after: 1)
        #expect(await fixture.service.current() == nil)
        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.sets.count == 6 && session.endedAt == tap && session.durationMinutes == 20)
        #expect(await fixture.recorder.finished.first?.end == tap)
        #expect(try await fixture.drafts.load() == nil)
        #expect(await fixture.activity.endCount == 1)
        #expect(fixture.analytics.events.last == .mixedSessionFinished(.completed, steps: 6))
    }

    @Test func undoWithinTheWindowPutsTheLastStepBack() async throws {
        let fixture = Fix()
        let (sessionID, _) = try await allStepsDone(fixture)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(3))
        await fixture.service.undo()
        let snapshot = try #require(await fixture.service.current())
        // The last step's clock resumes as if the tap never happened.
        #expect(snapshot.draft.stepEnds.count == 5 && snapshot.progress.currentIndex == 5)
        #expect(snapshot.progress.currentStepSeconds == 203 && !snapshot.canUndo)
        #expect(try await fixture.drafts.load()?.stepEnds.count == 5)
        let state = try #require(await fixture.activity.states.last)
        #expect(!state.isFinished && state.stepTimerStart == fixture.clock.now.addingTimeInterval(-203))

        await fixture.tick(after: 10)
        #expect(await fixture.service.current() != nil)
        #expect(try await fixture.workouts.session(id: sessionID) == nil)

        // The last step can be tapped again.
        await fixture.advance(after: 7)
        await fixture.tick(after: 5)
        #expect(try await fixture.workouts.session(id: sessionID)?.sets.last?.durationSeconds == 220)
    }

    @Test func terminerDuringTheWindowSavesOnce() async throws {
        let fixture = Fix()
        let (sessionID, tap) = try await allStepsDone(fixture)
        // A double tap does not skip the window.
        await fixture.advance(after: 1)
        #expect(await fixture.service.current() != nil)
        await fixture.advance(after: 1)
        #expect(await fixture.service.current() == nil)
        #expect(try await fixture.workouts.session(id: sessionID)?.endedAt == tap)

        // A tick already under way when the window expires saves nothing more (the keep-alive task itself has stopped).
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(5))
        await fixture.service.handleTick()
        #expect(await fixture.recorder.finished.count == 1)
        #expect(await fixture.activity.endCount == 1)
        #expect(fixture.analytics.events.map(\.name) == ["mixed-session-started", "mixed-session-finished"])
    }

    @Test func leavingTheScreenOrStoppingDuringTheWindowSavesAtTheTap() async throws {
        let fixture = Fix()
        let (sessionID, tap) = try await allStepsDone(fixture)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(1))
        await fixture.service.finishPending()
        #expect(try await fixture.workouts.session(id: sessionID)?.endedAt == tap)
        await fixture.service.finishPending()
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(5))
        await fixture.service.handleTick()
        #expect(await fixture.recorder.finished.count == 1)

        let stopped = Fix()
        let (stoppedID, stoppedTap) = try await allStepsDone(stopped)
        stopped.clock.set(date: stopped.clock.now.addingTimeInterval(2))
        await stopped.service.stop(saving: true)
        let session = try #require(try await stopped.workouts.session(id: stoppedID))
        #expect(session.endedAt == stoppedTap && session.sets.count == 6)
        #expect(stopped.analytics.events.last == .mixedSessionFinished(.completed, steps: 6))
    }

    /// The window's expiry while « Terminer » is being saved (suspended on HealthKit): one save only.
    @Test func expiryDuringAFinishInProgressSavesOnce() async throws {
        let gate = Gate()
        let fixture = Fix(finishGate: gate)
        let (sessionID, _) = try await allStepsDone(fixture)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(2))
        let finishing = Task { await fixture.service.handle(.advance) }
        await gate.waitForArrival()
        // The window expires on a tick already under way, and the screen is left, while the save waits on HealthKit.
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(5))
        await fixture.service.handleTick()
        await fixture.service.finishPending()
        await fixture.service.undo()
        await gate.open()
        await finishing.value
        #expect(try await fixture.workouts.session(id: sessionID)?.sets.count == 6)
        #expect(await fixture.recorder.finished.count == 1)
        #expect(fixture.analytics.events.map(\.name) == ["mixed-session-started", "mixed-session-finished"])
    }

    /// The process dies during the window: the next launch does not resume the finished session, it offers to save it, and
    /// saving keeps every step, ending at the last tap.
    @Test func aKilledProcessDuringTheWindowOffersTheSave() async throws {
        let fixture = Fix()
        let (sessionID, tap) = try await allStepsDone(fixture)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(600))

        let recorder = StubRunWorkoutRecorder(recoverable: true)
        let relaunched = fixture.relaunched(recorder: recorder)
        let offer = try #require(await relaunched.recoveryOffer())
        #expect(offer.stepEnds.count == 6)
        #expect(await !relaunched.reattach())
        #expect(await relaunched.current() == nil)
        await relaunched.saveInterrupted()
        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.sets.count == 6 && session.endedAt == tap && session.durationMinutes == 20)
        #expect(await recorder.saved.values.first?.end == tap)
        #expect(try await fixture.drafts.load() == nil)
    }
}
