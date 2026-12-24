import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// The target pace during the run: « Ralentis » on an easy run that is too fast, one announcement per interval effort, and
/// nothing when voice announcements are off.
@Suite(.timeLimit(.minutes(1)))
struct RunSessionPaceTests {
    private static let source = RunPaceEffort(meters: 5_000, seconds: 1_500, date: Date(timeIntervalSince1970: 0))

    private static let easy = RunLaunch(
        title: "Sortie facile", runType: .easy, targetMinutes: 40,
        paceTarget: RunPaceTarget(kind: .steady, range: RunPaceRange(fastest: 360, slowest: 390), source: source))

    @Test func easyRunTooFastSaysSlowDownOnce() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.easy)
        // 3.5 m/s, which is 4:46/km, for 200 s: much faster than 6:00/km.
        await fixture.push(RunTraceFactory.clean(meters: 700, speed: 3.5, start: fixture.start))
        #expect(await fixture.announcer.announcements == ["ralentis 360-390"])
    }

    @Test func easyRunInTheRangeOrSlowerSaysNothing() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(Self.easy)
        // 2.5 m/s, which is 6:40/km: slower than the target, nothing is said.
        await fixture.push(RunTraceFactory.clean(meters: 500, speed: 2.5, start: fixture.start))
        #expect(await fixture.announcer.announcements.isEmpty)
    }

    @Test func noPaceAnnouncementWithoutVoiceAnnouncements() async throws {
        let fixture = RunSessionFixture()
        fixture.preferences.setAnnouncesKilometres(false)
        _ = try await fixture.service.start(Self.easy)
        await fixture.push(RunTraceFactory.clean(meters: 700, speed: 3.5, start: fixture.start))
        #expect(await fixture.announcer.announcements.isEmpty)
    }

    @Test func intervalEffortTooFastIsSaidOnceAfterThirtySeconds() async throws {
        let fixture = RunSessionFixture()
        // Two 300 m efforts with no warm-up or recovery, target 5:00/km ± 5 s.
        let workout = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .meters(300), recoverySeconds: 0, cooldownMinutes: 0)
        let launch = RunLaunch(
            title: "Fractionné", runType: .intervals, intervals: workout,
            paceTarget: RunPaceTarget(kind: .effort, range: RunPaceRange(fastest: 295, slowest: 305), source: Self.source))
        _ = try await fixture.service.start(launch)
        // 4 m/s, which is 4:10/km: the first effort (75 s) is said to be too fast once; the second starts less than 3 min after.
        await fixture.push(RunTraceFactory.clean(meters: 600, speed: 4, start: fixture.start))
        let said = await fixture.announcer.announcements
        #expect(said == ["effort 1/2", "trop rapide 295-305", "effort 2/2 allure 250", "fractionné terminé allure 250"])
    }
}
