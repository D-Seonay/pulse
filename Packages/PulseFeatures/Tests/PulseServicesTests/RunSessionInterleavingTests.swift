import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// The draft kept up to date without a point, and the effects of a point that wait during a pause or a resume.
@Suite(.timeLimit(.minutes(1)))
struct RunSessionInterleavingTests {
    @Test func locationDeniedInterruptedRunKeepsItsDuration() async throws {
        let fixture = RunSessionFixture(location: StubRunLocationTracker(state: .denied))
        let snapshot = try await fixture.service.start(.free())
        for _ in 0..<30 { await fixture.tick(after: 10) }
        let draft = try #require(try await fixture.drafts.load())
        #expect(draft.updatedAt == fixture.start.addingTimeInterval(300))

        // The process dies; on the next launch, the HealthKit session is not recovered.
        let relaunched = fixture.relaunched()
        let offer = try #require(await relaunched.recoveryOffer())
        #expect(!offer.isStillRecording)
        #expect(offer.lastPointAt == fixture.start.addingTimeInterval(300))
        let recap = try await relaunched.saveInterrupted()
        #expect(recap.session.id == snapshot.sessionID)
        #expect(abs((recap.session.durationMinutes ?? 0) - 5) < 0.01)
        #expect(recap.session.distanceMeters == nil)
    }

    /// Positions all too imprecise to be kept (approximate location, no signal): the interrupted
    /// run lasts until its last known activity, not 0 minutes.
    @Test func interruptedRunWithoutRetainedPointKeepsItsDuration() async throws {
        let fixture = RunSessionFixture()
        let snapshot = try await fixture.service.start(.free())
        let blurred = (1...20).map { second in
            RunTraceFactory.point(northMeters: Double(second) * 3, second: second * 15, start: fixture.start, accuracy: 1_500)
        }
        await fixture.push(blurred)
        for _ in 0..<6 { await fixture.tick(after: 10) }
        let draft = try #require(try await fixture.drafts.load())
        #expect(!draft.points.isEmpty)
        let lastActivity = fixture.start.addingTimeInterval(360)
        #expect(draft.updatedAt == lastActivity)

        let relaunched = fixture.relaunched()
        let offer = try #require(await relaunched.recoveryOffer())
        #expect(offer.lastPointAt == lastActivity)
        let recap = try await relaunched.saveInterrupted()
        #expect(recap.session.id == snapshot.sessionID)
        #expect(recap.session.endedAt == lastActivity)
        #expect(abs((recap.session.durationMinutes ?? 0) - 6) < 0.01)
        #expect(recap.track == nil)
    }

    @Test func pausedRunKeepsItsDraftStill() async throws {
        let fixture = RunSessionFixture(location: StubRunLocationTracker(state: .denied))
        _ = try await fixture.service.start(.free())
        await fixture.tick(after: 10)
        await fixture.service.pause()
        let writes = await fixture.drafts.saveCount
        for _ in 0..<6 { await fixture.tick(after: 10) }
        #expect(await fixture.drafts.saveCount == writes)
    }

    /// A point whose effects (reminder, Live Activity) wait while a pause ends: they do not undo it.
    @Test func staleEffectsDoNotUndoAPause() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        let start = fixture.start
        await fixture.push([RunTraceFactory.point(northMeters: 0, second: 1, start: start)])
        let gate = Gate()
        await fixture.drafts.holdNextSave(at: gate)
        // 70 s later, 100 m further: draft, Live Activity and reminder are all due at the same point.
        let moved = RunTraceFactory.point(northMeters: 100, second: 70, start: start)
        fixture.clock.set(date: moved.timestamp)
        await fixture.location.push(moved)
        await gate.waitForArrival()

        await fixture.service.pause()
        await gate.open()
        await fixture.service.waitUntilHandled(points: 2)

        let calls = await fixture.reminders.calls
        let cancel = try #require(calls.lastIndex(of: .cancel))
        #expect(calls.suffix(from: cancel).count == 1)
        #expect(await fixture.activity.states.last?.isPaused == true)
        #expect(await fixture.service.current()?.isPaused == true)
    }

    /// The reverse: the effects of a point received during a pause do not undo the resume that ended while they waited.
    @Test func staleEffectsDoNotUndoAResume() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        let start = fixture.start
        await fixture.push([RunTraceFactory.point(northMeters: 0, second: 1, start: start)])
        await fixture.service.pause()
        let gate = Gate()
        await fixture.drafts.holdNextSave(at: gate)
        let still = RunTraceFactory.point(northMeters: 0, second: 70, start: start)
        fixture.clock.set(date: still.timestamp)
        await fixture.location.push(still)
        await gate.waitForArrival()

        await fixture.service.resume()
        await gate.open()
        await fixture.service.waitUntilHandled(points: 2)

        let resumedAt = still.timestamp
        #expect(await fixture.reminders.calls.last == .schedule(resumedAt.addingTimeInterval(RunSessionService.forgottenAfter)))
        #expect(await fixture.activity.states.last?.isPaused == false)
    }
}
