import Foundation
import PulseDomain
import PulseTestSupport
import Testing

@testable import PulseServices

/// Resuming after the process died without a live HealthKit workout (Health denied or unavailable, or a failed workout): a
/// recent draft is adopted without Health, also from a Live Activity button; a stale one is left to the recovery and the
/// Live Activity ends as interrupted.
@Suite(.timeLimit(.minutes(1)))
struct MixedSessionReattachTests {
    typealias Fix = MixedSessionFixture

    /// A fixture whose stores hold a draft with two steps done, last written `minutesAgo` before the fixture's clock.
    private func interrupted(minutesAgo: Double) -> (Fix, MixedDraft) {
        let draft = Fix.draft(stepEnds: [270, 510], updatedAt: Fix.start.addingTimeInterval(540))
        let fixture = Fix(draft: draft)
        fixture.clock.set(date: draft.updatedAt.addingTimeInterval(minutesAgo * 60))
        return (fixture, draft)
    }

    @Test func aRecentDraftResumesWithoutHealth() async throws {
        let (fixture, draft) = interrupted(minutesAgo: 30)
        let recorder = StubRunWorkoutRecorder(recoverable: false)
        let activity = StubMixedActivityController()
        let relaunched = fixture.relaunched(recorder: recorder, activity: activity)
        #expect(await relaunched.reattach())
        let snapshot = try #require(await relaunched.current())
        #expect(snapshot.draft.sessionID == draft.sessionID && snapshot.progress.currentIndex == 2)
        let state = try #require(await activity.states.last)
        #expect(state.staleDate == fixture.clock.now.addingTimeInterval(MixedSessionService.unrecordedActivityStaleAfter))

        // Without Health, a pause does not reach HealthKit, and the finish writes one workout from the draft.
        await relaunched.pause()
        await relaunched.resume()
        #expect(await recorder.pauseDates.isEmpty)
        for _ in 0..<4 {
            fixture.clock.set(date: fixture.clock.now.addingTimeInterval(200))
            await relaunched.advance()
        }
        await relaunched.finishPending()
        let session = try #require(try await fixture.workouts.session(id: draft.sessionID))
        #expect(session.sets.count == 6)
        #expect(await recorder.finished.isEmpty)
        #expect(await recorder.saved.count == 1)
    }

    @Test func aLiveActivityButtonAdoptsARecentDraft() async throws {
        let (fixture, draft) = interrupted(minutesAgo: 30)
        let relaunched = fixture.relaunched(recorder: StubRunWorkoutRecorder(recoverable: false))
        await relaunched.handle(.advance)
        let snapshot = try #require(await relaunched.current())
        #expect(snapshot.draft.sessionID == draft.sessionID && snapshot.draft.stepEnds.count == 3)
        #expect(try await fixture.drafts.load()?.stepEnds.count == 3)
    }

    @Test func aStaleDraftIsNotAdoptedAndTheActivityEndsInterrupted() async throws {
        let (fixture, draft) = interrupted(minutesAgo: 5 * 60)
        let activity = StubMixedActivityController()
        let relaunched = fixture.relaunched(recorder: StubRunWorkoutRecorder(recoverable: false), activity: activity)
        #expect(await !relaunched.reattach())
        await relaunched.handle(.advance)
        #expect(await relaunched.current() == nil)
        #expect(await activity.endInterruptedCount == 1)
        #expect(await activity.states.isEmpty)
        // The draft stays for the recovery to save or discard.
        #expect(await relaunched.recoveryOffer()?.sessionID == draft.sessionID)
        #expect(try await fixture.drafts.load()?.stepEnds == [270, 510])

        // Without any draft, a button of a leftover activity only ends it.
        let empty = Fix()
        let leftover = StubMixedActivityController()
        await empty.relaunched(recorder: StubRunWorkoutRecorder(), activity: leftover).handle(.pause)
        #expect(await leftover.endInterruptedCount == 1)
    }

    @Test func aLiveHealthWorkoutStillResumesWithHealth() async throws {
        let (fixture, _) = interrupted(minutesAgo: 5 * 60)
        let recorder = StubRunWorkoutRecorder(recoverable: true)
        let relaunched = fixture.relaunched(recorder: recorder)
        #expect(await relaunched.reattach())
        await relaunched.pause()
        #expect(await recorder.pauseDates == [fixture.clock.now])
    }

    /// A draft whose Health workout was already written (a finish whose save failed) is never resumed: the recovery saves it
    /// with that workout.
    @Test func aDraftBeingFinishedIsNotResumed() async throws {
        var draft = Fix.draft(stepEnds: [270, 510], updatedAt: Fix.start.addingTimeInterval(540))
        draft.healthKitUUID = UUID()
        let fixture = Fix(draft: draft)
        fixture.clock.set(date: draft.updatedAt.addingTimeInterval(60))
        let recorder = StubRunWorkoutRecorder(recoverable: false)
        let relaunched = fixture.relaunched(recorder: recorder)
        #expect(await !relaunched.reattach())
        await relaunched.saveInterrupted()
        #expect(try await fixture.workouts.session(id: draft.sessionID)?.healthKitUUID == draft.healthKitUUID?.uuidString)
        #expect(await recorder.saved.isEmpty)
    }
}
