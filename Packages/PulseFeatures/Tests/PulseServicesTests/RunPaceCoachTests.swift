import Foundation
import PulseDomain
import PulseServices
import Testing

/// When to say that the pace is out of the target: 60 s too fast on an easy run, once per interval effort after
/// 30 s, never twice within 3 min.
struct RunPaceCoachTests {
    private static let source = RunPaceEffort(meters: 5_000, seconds: 1_500, date: Date(timeIntervalSince1970: 0))
    private static let easy = RunPaceTarget(kind: .steady, range: RunPaceRange(fastest: 360, slowest: 390), source: source)
    private static let efforts = RunPaceTarget(kind: .effort, range: RunPaceRange(fastest: 295, slowest: 305), source: source)

    /// Moves `pace` from second `from` to `to` inclusive, one reading per second, and returns the announcements with their instant.
    private func steady(_ coach: inout RunPaceCoach, pace: Int?, from: Int, to: Int) -> [(Int, RunPaceAlert)] {
        (from...to).compactMap { second in
            coach.alert(target: Self.easy, reading: .steady(pace: pace), movingSeconds: Double(second)).map { (second, $0) }
        }
    }

    @Test func easyRunSaysSlowDownAfterSixtySecondsTooFast() {
        var coach = RunPaceCoach()
        let said = steady(&coach, pace: 340, from: 100, to: 200)
        #expect(said.map(\.0) == [160])
        #expect(said.first?.1 == .slowDown(RunPaceRange(fastest: 360, slowest: 390)))
    }

    @Test func aPaceBackInTheRangeRestartsTheCount() {
        var coach = RunPaceCoach()
        #expect(steady(&coach, pace: 340, from: 0, to: 50).isEmpty)
        #expect(steady(&coach, pace: 365, from: 51, to: 51).isEmpty)
        // With no pace (start of a km without 30 s of history), the streak also restarts from zero.
        #expect(steady(&coach, pace: 340, from: 52, to: 100).isEmpty)
        #expect(steady(&coach, pace: nil, from: 101, to: 101).isEmpty)
        #expect(steady(&coach, pace: 340, from: 102, to: 162).map(\.0) == [162])
    }

    @Test func slowerThanTheRangeIsNeverSaidOnAnEasyRun() {
        var coach = RunPaceCoach()
        #expect(steady(&coach, pace: 450, from: 0, to: 1_000).isEmpty)
        // The fast bound itself is within the target.
        #expect(steady(&coach, pace: 360, from: 1_001, to: 2_000).isEmpty)
    }

    @Test func twoPaceAnnouncementsAreAtLeastThreeMinutesApart() {
        var coach = RunPaceCoach()
        let said = steady(&coach, pace: 330, from: 0, to: 600)
        // 60 s, then 3 min later at the earliest (240), then 420.
        #expect(said.map(\.0) == [60, 240, 420, 600])
    }

    @Test func aPauseRestartsTheCount() {
        var coach = RunPaceCoach()
        #expect(steady(&coach, pace: 330, from: 0, to: 40).isEmpty)
        coach.pause()
        #expect(steady(&coach, pace: 330, from: 41, to: 100).isEmpty)
        #expect(steady(&coach, pace: 330, from: 101, to: 101).map(\.0) == [101])
    }

    @Test func effortIsJudgedOnceAfterThirtySeconds() {
        var coach = RunPaceCoach()
        func read(_ index: Int, _ elapsed: Double, _ pace: Int?, at moving: Double) -> RunPaceAlert? {
            coach.alert(target: Self.efforts, reading: .effort(index: index, elapsed: elapsed, pace: pace), movingSeconds: moving)
        }
        let range = RunPaceRange(fastest: 295, slowest: 305)
        #expect(read(1, 29, 260, at: 629) == nil)
        #expect(read(1, 30, 260, at: 630) == .tooFast(range))
        #expect(read(1, 40, 260, at: 640) == nil)
        // The next effort, too slow, waits until 3 min have passed since the last announcement.
        #expect(read(3, 35, 340, at: 780) == nil)
        #expect(read(3, 60, 340, at: 810) == .tooSlow(range))
        // Within the target, nothing is said; the effort is still to be judged if it drifts afterwards.
        #expect(read(5, 40, 300, at: 1_100) == nil)
        #expect(read(5, 50, 320, at: 1_110) == .tooSlow(range))
        #expect(read(7, 40, nil, at: 1_400) == nil)
    }

    @Test func readingsThatDoNotMatchTheTargetSayNothing() {
        var coach = RunPaceCoach()
        #expect(coach.alert(target: Self.efforts, reading: .steady(pace: 200), movingSeconds: 500) == nil)
        #expect(coach.alert(target: Self.easy, reading: .effort(index: 1, elapsed: 60, pace: 200), movingSeconds: 500) == nil)
        #expect(coach.alert(target: Self.easy, reading: .idle, movingSeconds: 500) == nil)
    }
}
