import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// Losing GPS mid-run is visible (issue #206): the state goes back to searching after a few seconds without a point or at
/// the end of the location stream, and the Live Activity carries a stale date that each update pushes back.
@Suite(.timeLimit(.minutes(1)))
struct RunSignalLossTests {
    /// 20 s of running at 3 m/s, accuracy 5 m: the signal is « Prêt ».
    private func trace() -> [RunTrackPoint] {
        RunTraceFactory.clean(meters: 60, speed: 3, start: RunSessionFixture.start)
    }

    private func started(_ fixture: RunSessionFixture) async throws -> RunSnapshot {
        _ = try await fixture.service.start(.free())
        await fixture.push(trace())
        return try #require(await fixture.service.current())
    }

    // MARK: Signal

    @Test func theSignalGoesBackToSearchingAfterSecondsWithoutAPoint() async throws {
        let fixture = RunSessionFixture()
        let running = try await started(fixture)
        #expect(running.gps == .ready && !running.signalLost)
        // 5 s without a point: nothing yet.
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.gps == .ready)
        // 10 s without a point: the signal is considered lost, the distance stays that of the last point.
        await fixture.tick(after: 5)
        let lost = try #require(await fixture.service.current())
        #expect(lost.gps == .searching && lost.signalLost)
        #expect(lost.distanceMeters == running.distanceMeters)
        // A point comes back: so does the signal.
        let last = try #require(trace().last)
        let next = RunTraceFactory.point(northMeters: 100, second: 40, start: fixture.start)
        #expect(next.timestamp > last.timestamp)
        await fixture.push([next])
        let back = try #require(await fixture.service.current())
        #expect(back.gps == .ready && !back.signalLost)
    }

    @Test func theScreenIsToldAsSoonAsTheSignalDrops() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let snapshots = await fixture.service.snapshots()
        await fixture.tick(after: RunSessionService.signalLostAfter)
        var received: RunSnapshot?
        for await snapshot in snapshots where snapshot.signalLost {
            received = snapshot
            break
        }
        #expect(received?.gps == .searching)
    }

    /// While paused, nothing is signaled: the runner is stopped, the system may suspend its points. On resume, the silence
    /// is counted from the resume.
    @Test func nothingIsSignalledWhilePaused() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.service.pause()
        await fixture.tick(after: 30)
        let paused = try #require(await fixture.service.current())
        #expect(paused.isPaused && paused.gps == .ready && !paused.signalLost)
        fixture.advance(minutes: 1)
        await fixture.service.resume()
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == false)
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == true)
    }

    /// Stopped (red light, treadmill), the system says « immobile » and suspends its points: this is not a loss of
    /// signal, however long the silence.
    @Test func aStationaryRunnerHasNotLostTheSignal() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.push(event: .stationary)
        await fixture.tick(after: 15)
        await fixture.tick(after: 15)
        await fixture.tick(after: 180)
        let still = try #require(await fixture.service.current())
        #expect(still.gps == .ready && !still.signalLost)
        // It starts again: a point arrives, then nothing more without the system saying « immobile »: that is a lost signal.
        await fixture.push([RunTraceFactory.point(northMeters: 70, second: 240, start: fixture.start)])
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == false)
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == true)
    }

    @Test func aPositionTheSystemCannotGiveIsALostSignalAtOnce() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.push(event: .unavailable)
        let lost = try #require(await fixture.service.current())
        #expect(lost.gps == .searching && lost.signalLost && !lost.positionUnavailable)
    }

    // MARK: Stream restart

    @Test func aClosedStreamIsRestartedAndTheDistanceGoesOn() async throws {
        let fixture = RunSessionFixture()
        let running = try await started(fixture)
        await fixture.endLocationStream(untilStarts: 2)
        #expect(fixture.restarts.delays == [5])
        #expect(await fixture.location.backgroundStarts == [true, true])
        #expect(await fixture.service.current()?.signalLost == true)
        // The restarted stream delivers points: the signal returns and the distance resumes.
        await fixture.push([RunTraceFactory.point(northMeters: 90, second: 30, start: fixture.start),
                            RunTraceFactory.point(northMeters: 120, second: 40, start: fixture.start)])
        let back = try #require(await fixture.service.current())
        #expect(back.gps == .ready && !back.signalLost && !back.positionUnavailable)
        #expect((back.distanceMeters ?? 0) > (running.distanceMeters ?? 0))
    }

    /// Restarts are bounded and spaced out: three attempts, at 5, 15 then 30 s. After that the screen says the position is
    /// unavailable, without promising its return, and nothing is restarted anymore.
    @Test func restartsAreBoundedThenThePositionIsSaidUnavailable() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        for starts in 2...4 {
            await fixture.endLocationStream(untilStarts: starts)
            #expect(await fixture.service.current()?.positionUnavailable == false)
        }
        let snapshots = await fixture.service.snapshots()
        await fixture.location.endStream()
        var received: RunSnapshot?
        for await snapshot in snapshots where snapshot.positionUnavailable {
            received = snapshot
            break
        }
        #expect(received?.signalLost == true)
        #expect(fixture.restarts.delays == [5, 15, 30])
        #expect(await fixture.location.startCount == 4)
        // The run goes on by time.
        #expect(await fixture.service.current() != nil)
    }

    @Test func aRunStillWaitingForItsFirstFixHasNotLostTheSignal() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        await fixture.tick(after: 30)
        let waiting = try #require(await fixture.service.current())
        #expect(waiting.gps == .searching && !waiting.signalLost)
    }

    @Test func theEndOfTheLocationStreamPutsTheRunBackToSearching() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let snapshots = await fixture.service.snapshots()
        // The system closes the stream (location turned off in settings) without the run stopping.
        await fixture.location.endStream()
        var received: RunSnapshot?
        for await snapshot in snapshots where snapshot.signalLost {
            received = snapshot
            break
        }
        #expect(received?.gps == .searching)
        // The run goes on: its time keeps running, the draft stays.
        #expect(await fixture.service.current() != nil)
        #expect(try await fixture.drafts.load() != nil)
    }

    @Test func finishingTheRunIsNotASignalLoss() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let data = try await fixture.service.finish()
        #expect(data.session.status == .completed)
        #expect(await fixture.service.current() == nil)
    }

    // MARK: Live Activity

    @Test func theActivityCarriesAStaleDateThatEachUpdatePushesBack() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        let stale = RunSessionService.activityStaleAfter
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(stale))
        // Points update the activity every 15 s: the stale date moves with them.
        await fixture.push(trace())
        #expect(await fixture.activity.states.count == 2)
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(15 + stale))
    }

    @Test func theKeepAliveTickRefreshesTheStaleDateWithoutAnyPoint() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        // 10 s: too early for an update (15 s cadence).
        await fixture.tick(after: 10)
        #expect(await fixture.activity.states.count == 1)
        // 20 s: the keep-alive tick updates the activity, without a point.
        await fixture.tick(after: 10)
        #expect(await fixture.activity.states.count == 2)
        let refreshed = try #require(await fixture.activity.states.last)
        #expect(refreshed.staleDate == fixture.start.addingTimeInterval(20 + RunSessionService.activityStaleAfter))
        #expect(refreshed.timerStart == fixture.start && !refreshed.isPaused)
    }

    @Test func aPausedRunNeverGoesStale() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.service.pause()
        #expect(await fixture.activity.states.last?.isPaused == true)
        #expect(await fixture.activity.states.last?.staleDate == nil)
        // While paused, the keep-alive tick does not touch the activity.
        let count = await fixture.activity.states.count
        await fixture.tick(after: 60)
        #expect(await fixture.activity.states.count == count)
        fixture.advance(minutes: 1)
        await fixture.service.resume()
        let resumedAt = fixture.clock.now
        #expect(await fixture.activity.states.last?.staleDate == resumedAt.addingTimeInterval(RunSessionService.activityStaleAfter))
    }

    /// Without location, nothing keeps the app awake in the background: the activity does not call itself interrupted after two minutes,
    /// but a killed app no longer leaves the timer running up to the system's 8 h limit (#291).
    @Test func aRunWithoutLocationGoesStaleOnlyAfterHours() async throws {
        let fixture = RunSessionFixture(location: StubRunLocationTracker(state: .denied))
        _ = try await fixture.service.start(.free())
        let stale = RunSessionService.unlocatedActivityStaleAfter
        #expect(stale >= 3 * 3_600)
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(stale))
        await fixture.tick(after: 20)
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(20 + stale))
    }

    /// Stationary, the system suspends points and may suspend the app: the activity, updated right away, waits for the
    /// forgotten run reminder before calling itself interrupted (#291). The first point brings it back to two minutes.
    @Test func aStationaryRunnerWaitsForTheForgottenReminderBeforeGoingStale() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let count = await fixture.activity.states.count
        await fixture.push(event: .stationary)
        #expect(await fixture.activity.states.count == count + 1)
        let still = try #require(await fixture.activity.states.last)
        #expect(still.staleDate == fixture.clock.now.addingTimeInterval(RunSessionService.forgottenAfter))
        // A second « immobile » updates nothing.
        await fixture.push(event: .stationary)
        #expect(await fixture.activity.states.count == count + 1)
        await fixture.tick(after: 20)
        #expect(await fixture.activity.states.last?.staleDate == fixture.clock.now.addingTimeInterval(RunSessionService.forgottenAfter))
        let next = RunTraceFactory.point(northMeters: 100, second: 60, start: fixture.start)
        await fixture.push([next])
        await fixture.tick(after: 15)
        #expect(await fixture.activity.states.last?.staleDate == fixture.clock.now.addingTimeInterval(RunSessionService.activityStaleAfter))
    }
}
