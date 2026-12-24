import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// Guided intervals during the run: announcements at each block, Live Activity, pause, « Bloc suivant », resume after a crash
/// and the pace of each effort at the end.
@Suite(.timeLimit(.minutes(1)))
struct RunSessionIntervalTests {
    /// 1 min of warm-up, 2 × 300 m with 30 s of recovery, no cool-down.
    private static let workout = IntervalWorkout(warmupMinutes: 1, repetitions: 2, effort: .meters(300), recoverySeconds: 30,
                                                 cooldownMinutes: 0)
    private static let launch = RunLaunch(title: "Fractionné", runType: .intervals, intervals: workout)

    @Test func startAnnouncesTheFirstBlockAndShowsItInTheLiveActivity() async throws {
        let fixture = RunSessionFixture()
        let snapshot = try await fixture.service.start(Self.launch)
        #expect(await fixture.announcer.announcements == ["warmup 0/2"])
        #expect(snapshot.interval?.current?.block.kind == .warmup)
        let state = try #require(await fixture.activity.states.last)
        #expect(state.interval == RunActivityInterval(block: IntervalBlock(kind: .warmup, repetition: 0, length: .seconds(60)),
                                                      repetitions: 2, endsAt: fixture.start.addingTimeInterval(60)))
    }

    @Test func timeBlocksChangeOnTicksAndDistanceBlocksOnPoints() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        // The warm-up ends at 60 s, even without a point.
        await fixture.tick(after: 59)
        #expect(await fixture.announcer.announcements == ["warmup 0/2"])
        await fixture.tick(after: 1)
        #expect(await fixture.announcer.announcements == ["warmup 0/2", "effort 1/2"])
        #expect(await fixture.service.current()?.interval?.current?.block.kind == .effort)
        #expect(await fixture.activity.states.last?.interval?.block.kind == .effort)
        // The 300 m effort at 3 m/s: 100 s later, recovery starts, with the effort's pace (333 s/km).
        let points = RunTraceFactory.clean(meters: 330, speed: 3, start: fixture.start.addingTimeInterval(60))
        await fixture.push(points)
        let said = await fixture.announcer.announcements
        #expect(said.count == 3)
        let recovery = try #require(said.last)
        #expect(recovery.hasPrefix("recovery 1/2 allure "))
        let pace = try #require(Int(recovery.split(separator: " ").last ?? ""))
        #expect(abs(pace - 333) <= 5)
    }

    @Test func pauseFreezesTheCurrentBlock() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 30)
        await fixture.service.pause()
        let paused = try #require(await fixture.activity.states.last?.interval)
        #expect(paused.block.kind == .warmup && paused.endsAt == nil)
        // Ten minutes paused: the warm-up does not end.
        for _ in 0..<10 { await fixture.tick(after: 60) }
        #expect(await fixture.announcer.announcements == ["warmup 0/2"])
        await fixture.service.resume()
        let snapshot = try #require(await fixture.service.current())
        #expect(snapshot.interval?.current?.block.kind == .warmup)
        #expect(snapshot.interval?.remainingSeconds(at: snapshot.movingSeconds) == 30)
        #expect(await fixture.activity.states.last?.interval?.endsAt == fixture.clock.now.addingTimeInterval(30))
        await fixture.tick(after: 30)
        #expect(await fixture.announcer.announcements == ["warmup 0/2", "effort 1/2"])
    }

    @Test func nextBlockEndsTheCurrentOneAndIsKeptInTheDraft() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 20)
        await fixture.service.skipIntervalBlock(index: 0)
        #expect(await fixture.announcer.announcements == ["warmup 0/2", "effort 1/2"])
        #expect(try await fixture.drafts.load()?.intervalSkips == [RunIntervalSkip(blockIndex: 0, seconds: 20)])
        // While paused, the gesture does nothing.
        await fixture.service.pause()
        await fixture.service.skipIntervalBlock(index: 1)
        #expect(try await fixture.drafts.load()?.intervalSkips == [RunIntervalSkip(blockIndex: 0, seconds: 20)])
    }

    @Test func nextBlockTouchedJustAfterATimedBlockEndsDoesNotSkipTheNextOne() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 59)
        // The screen still shows the warm-up (« 0:01 »): the gesture arrives 0.4 s after its end, before the next tick.
        fixture.clock.set(date: fixture.start.addingTimeInterval(60.4))
        await fixture.service.skipIntervalBlock(index: 0)
        #expect(try await fixture.drafts.load()?.intervalSkips == [])
        let progress = try #require(await fixture.service.current()?.interval)
        #expect(progress.current?.index == 1 && progress.current?.startSeconds == 60)
        await fixture.tick(after: 0.6)
        #expect(await fixture.announcer.announcements == ["warmup 0/2", "effort 1/2"])
    }

    @Test func ticksEverySecondDuringTheWorkoutThenEveryTenSeconds() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        #expect(fixture.ticks.intervals == [RunSessionService.intervalTick])
        await fixture.tick(after: 60)
        await fixture.tick(after: 5)
        await fixture.service.skipIntervalBlock(index: 1)
        await fixture.tick(after: 30)
        #expect(fixture.ticks.intervals == [RunSessionService.intervalTick], "One second as long as the intervals last")
        await fixture.tick(after: 5)
        await fixture.service.skipIntervalBlock(index: 3)
        #expect(await fixture.service.current()?.interval?.isFinished == true)
        #expect(fixture.ticks.intervals == [RunSessionService.intervalTick, RunSessionService.draftInterval])
        // The following ticks arrive on the new stream.
        await fixture.tick(after: 10)
        #expect(try await fixture.drafts.load()?.updatedAt == fixture.clock.now)
    }

    @Test func freeRunTicksEveryTenSeconds() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        #expect(fixture.ticks.intervals == [RunSessionService.draftInterval])
    }

    @Test func movingTimeOfThePointsIsKeptAcrossTicksAndPauses() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        await fixture.push(RunTraceFactory.clean(meters: 120, speed: 3, start: fixture.start.addingTimeInterval(1)))
        await fixture.service.pause()
        fixture.advance(minutes: 1)
        await fixture.service.resume()
        let resumeAt = fixture.clock.now
        await fixture.push(RunTraceFactory.clean(meters: 60, speed: 3, start: resumeAt.addingTimeInterval(1)))
        let active = try #require(await fixture.service.run)
        #expect(!active.samples.isEmpty)
        #expect(active.samples == active.builder.segmentSamples(pauses: active.draft.pauses))
    }

    @Test func announcementsFollowTheExistingSwitch() async throws {
        let fixture = RunSessionFixture()
        fixture.preferences.setAnnouncesKilometres(false)
        _ = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 60)
        #expect(await fixture.announcer.announcements.isEmpty)
        #expect(await fixture.activity.states.last?.interval?.block.kind == .effort)
    }

    @Test func blockSurvivesACrashWithoutBeingAnnouncedAgain() async throws {
        let fixture = RunSessionFixture()
        let started = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 15)
        await fixture.service.skipIntervalBlock(index: 0)
        await fixture.tick(after: 10)

        // The process dies; on the next launch, the HealthKit session is still running and the run is reattached.
        let recorder = StubRunWorkoutRecorder(recoverable: true)
        let announcer = StubRunAnnouncer()
        let relaunched = fixture.relaunched(recorder: recorder, announcer: announcer)
        let snapshot = try #require(await relaunched.reattach())
        #expect(snapshot.sessionID == started.sessionID)
        let current = try #require(snapshot.interval?.current)
        #expect(current.block.kind == .effort && current.startSeconds == 15)
        #expect(await announcer.announcements.isEmpty)
    }

    @Test func reattachAnnouncesABlockThatChangedWhileTheAppWasDead() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 50)
        #expect(try await fixture.drafts.load()?.updatedAt == fixture.start.addingTimeInterval(50))
        // The app dies during the warm-up, which ends at 60 s; it comes back at 80 s, during the effort.
        fixture.clock.set(date: fixture.start.addingTimeInterval(80))
        let announcer = StubRunAnnouncer()
        let relaunched = fixture.relaunched(recorder: StubRunWorkoutRecorder(recoverable: true), announcer: announcer)
        let snapshot = try #require(await relaunched.reattach())
        #expect(snapshot.interval?.current?.index == 1)
        #expect(await announcer.announcements == ["effort 1/2"])
    }

    @Test func finishStoresThePaceOfEachEffort() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        // 60 s of warm-up at 2 m/s, 300 m at 4 m/s, 30 s of recovery at 2 m/s, 300 m at 4 m/s.
        let points = RunTraceFactory.legs([(120, 2), (300, 4), (60, 2), (300, 4)], start: fixture.start)
        await fixture.push(points)
        let recap = try await fixture.service.finish()
        let efforts = try #require(recap.track?.intervalEfforts)
        #expect(efforts.map(\.repetition) == [1, 2])
        for effort in efforts {
            #expect(abs(effort.seconds - 75) <= 2)
            #expect(abs((effort.paceSecondsPerKm ?? 0) - 250) <= 8)
        }
        #expect(try await fixture.tracks.track(for: recap.session.id)?.intervalEfforts == efforts)
    }

    @Test func freeRunHasNoIntervals() async throws {
        let fixture = RunSessionFixture()
        let snapshot = try await fixture.service.start(.free())
        #expect(snapshot.interval == nil)
        #expect(await fixture.activity.states.last?.interval == nil)
        await fixture.push(RunTraceFactory.clean(meters: 200, speed: 3, start: fixture.start))
        let recap = try await fixture.service.finish()
        #expect(recap.track?.intervalEfforts == [])
    }
}
