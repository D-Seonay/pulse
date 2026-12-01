import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// Le fractionné guidé pendant la course : annonces à chaque bloc, Live Activity, pause, « Bloc suivant », reprise après un crash
/// et allure de chaque effort à la fin.
@Suite(.timeLimit(.minutes(1)))
struct RunSessionIntervalTests {
    /// 1 min d'échauffement, 2 × 300 m avec 30 s de récupération, sans retour au calme.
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
        // L'échauffement se termine à 60 s, même sans point.
        await fixture.tick(after: 59)
        #expect(await fixture.announcer.announcements == ["warmup 0/2"])
        await fixture.tick(after: 1)
        #expect(await fixture.announcer.announcements == ["warmup 0/2", "effort 1/2"])
        #expect(await fixture.service.current()?.interval?.current?.block.kind == .effort)
        #expect(await fixture.activity.states.last?.interval?.block.kind == .effort)
        // L'effort de 300 m à 3 m/s : 100 s plus tard, la récupération commence, avec l'allure de l'effort (333 s/km).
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
        // Dix minutes en pause : l'échauffement ne finit pas.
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
        // En pause, le geste ne fait rien.
        await fixture.service.pause()
        await fixture.service.skipIntervalBlock(index: 1)
        #expect(try await fixture.drafts.load()?.intervalSkips == [RunIntervalSkip(blockIndex: 0, seconds: 20)])
    }

    @Test func nextBlockTouchedJustAfterATimedBlockEndsDoesNotSkipTheNextOne() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.launch)
        await fixture.tick(after: 59)
        // L'écran montre encore l'échauffement (« 0:01 ») : le geste arrive 0,4 s après sa fin, avant le top suivant.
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
        #expect(fixture.ticks.intervals == [RunSessionService.intervalTick], "Une seconde tant que le fractionné dure")
        await fixture.tick(after: 5)
        await fixture.service.skipIntervalBlock(index: 3)
        #expect(await fixture.service.current()?.interval?.isFinished == true)
        #expect(fixture.ticks.intervals == [RunSessionService.intervalTick, RunSessionService.draftInterval])
        // Les tops suivants arrivent sur le nouveau flux.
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

        // Le processus meurt ; au lancement suivant, la séance HealthKit tourne encore et la course est rattachée.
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
        // L'app meurt pendant l'échauffement, qui finit à 60 s ; elle revient à 80 s, pendant l'effort.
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
        // 60 s d'échauffement à 2 m/s, 300 m à 4 m/s, 30 s de récupération à 2 m/s, 300 m à 4 m/s.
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
