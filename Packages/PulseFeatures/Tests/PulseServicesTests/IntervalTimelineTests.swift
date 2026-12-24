import Foundation
import PulseDomain
import Testing

@testable import PulseServices

@Suite("Guided intervals: block-by-block progress")
struct IntervalTimelineTests {
    /// 2 min of warmup, 3 × 400 m with 60 s of recovery, 1 min of cooldown.
    private let workout = IntervalWorkout(warmupMinutes: 2, repetitions: 3, effort: .meters(400), recoverySeconds: 60,
                                          cooldownMinutes: 1)

    /// One point per second at `speed` m/s, from 0 to `seconds`.
    private func samples(seconds: Int, speed: Double = 4) -> [RunSegmentSample] {
        (0...seconds).map { RunSegmentSample(seconds: Double($0), meters: Double($0) * speed) }
    }

    @Test("at the start, the first block is in progress")
    func firstBlockAtStart() throws {
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [], movingSeconds: 0)
        let current = try #require(progress.current)
        #expect(current.index == 0 && current.block.kind == .warmup && current.startSeconds == 0)
        #expect(progress.blockCount == 7 && progress.repetitions == 3 && !progress.isFinished)
    }

    @Test("a timed block ends at its duration, in moving time")
    func timeBlockEndsAtItsDuration() throws {
        let before = IntervalTimeline.progress(of: workout, samples: samples(seconds: 119), skips: [], movingSeconds: 119)
        #expect(before.current?.index == 0)
        let after = IntervalTimeline.progress(of: workout, samples: samples(seconds: 120), skips: [], movingSeconds: 120)
        let current = try #require(after.current)
        #expect(current.index == 1 && current.block == IntervalBlock(kind: .effort, repetition: 1, length: .meters(400)))
        #expect(current.startSeconds == 120 && current.startMeters == 480)
    }

    @Test("a distance block ends when the distance is covered, at the interpolated instant")
    func distanceBlockEndsWhenCovered() throws {
        // Warmup until 120 s (480 m); the 400 m effort ends at 880 m, that is 220 s at 4 m/s.
        let during = IntervalTimeline.progress(of: workout, samples: samples(seconds: 219), skips: [], movingSeconds: 219)
        #expect(during.current?.index == 1)
        #expect(during.current.map { during.coveredMeters(of: $0) } == 396)
        #expect(during.remainingMeters == 4)
        let after = IntervalTimeline.progress(of: workout, samples: samples(seconds: 230), skips: [], movingSeconds: 230)
        let recovery = try #require(after.current)
        #expect(recovery.block.kind == .recovery && recovery.startSeconds == 220 && recovery.startMeters == 880)
        #expect(after.spans[1].endSeconds == 220 && after.spans[1].endMeters == 880)
        #expect(after.remainingSeconds(at: 230) == 50)
    }

    @Test("interpolation between two spaced points")
    func distanceIsInterpolatedBetweenSparsePoints() throws {
        let sparse = [RunSegmentSample(seconds: 0, meters: 0), RunSegmentSample(seconds: 100, meters: 300),
                      RunSegmentSample(seconds: 200, meters: 700)]
        let simple = IntervalWorkout(warmupMinutes: 0, repetitions: 1, effort: .meters(500), recoverySeconds: 0, cooldownMinutes: 0)
        let progress = IntervalTimeline.progress(of: simple, samples: sparse, skips: [], movingSeconds: 200)
        // 500 m is reached halfway between 300 m (100 s) and 700 m (200 s).
        #expect(progress.spans.first?.endSeconds == 150)
        #expect(progress.isFinished && progress.current == nil)
    }

    @Test("without distance, a distance block does not end on its own")
    func distanceBlockWaitsWithoutLocation() {
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [], movingSeconds: 900)
        #expect(progress.current?.index == 1)
        #expect(progress.remainingMeters == nil)
    }

    @Test("« Bloc suivant » ends the current block at the instant of the gesture, once")
    func skipEndsTheCurrentBlock() throws {
        let progress = IntervalTimeline.progress(
            of: workout, samples: [], skips: [RunIntervalSkip(blockIndex: 0, seconds: 30), RunIntervalSkip(blockIndex: 1, seconds: 200)],
            movingSeconds: 250)
        // The warmup stops at 30 s; the effort, with no distance, at 200 s; the recovery runs from 200 s.
        #expect(progress.spans.map(\.endSeconds) == [30, 200, nil])
        let current = try #require(progress.current)
        #expect(current.block.kind == .recovery && current.startSeconds == 200)
        #expect(progress.remainingSeconds(at: 250) == 10)
    }

    @Test("a gesture from an old draft, without a block, ends the current block at its instant, once")
    func legacySkipEndsTheBlockInProgress() {
        // A gesture at 10 s: the warmup ends there. The second, at the same instant, falls at the start of the effort: nothing to skip.
        let skips = [RunIntervalSkip(blockIndex: nil, seconds: 10), RunIntervalSkip(blockIndex: nil, seconds: 10)]
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: skips, movingSeconds: 20)
        #expect(progress.current?.index == 1)
    }

    @Test("a gesture made just after a timed block ends does not end the next block")
    func skipJustAfterATimedBlockEndsIsIgnored() throws {
        // Effort 1 (0 to 90 s), recovery (90 to 180 s), effort 2: the gesture targets the recovery, which ended at 180 s, 0.4 s too late.
        let timed = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .seconds(90), recoverySeconds: 90, cooldownMinutes: 0)
        let progress = IntervalTimeline.progress(of: timed, samples: [], skips: [RunIntervalSkip(blockIndex: 1, seconds: 180.4)],
                                                 movingSeconds: 200)
        let current = try #require(progress.current)
        #expect(current.index == 2 && current.block.kind == .effort && current.startSeconds == 180)
        #expect(progress.spans.map(\.endSeconds) == [90, 180, nil])
    }

    @Test("a late GPS point that ends the block before the gesture: the gesture does not end the next block")
    func skipAfterALateDistanceEndIsIgnored() throws {
        // The 400 m effort ends at 220 s (880 m) according to the points; the gesture, at 221 s, targeted that effort.
        let progress = IntervalTimeline.progress(of: workout, samples: samples(seconds: 230),
                                                 skips: [RunIntervalSkip(blockIndex: 1, seconds: 221)], movingSeconds: 230)
        let current = try #require(progress.current)
        #expect(current.block.kind == .recovery && current.startSeconds == 220)
        #expect(progress.remainingSeconds(at: 230) == 50)
    }

    @Test("a gesture ends only the block it targets")
    func skipOnlyEndsItsBlock() {
        // A gesture targeting the effort (index 1) made during the warmup ends neither the warmup nor the effort before it starts.
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [RunIntervalSkip(blockIndex: 1, seconds: 30)],
                                                 movingSeconds: 200)
        #expect(progress.current?.index == 1 && progress.current?.startSeconds == 120)
    }

    @Test("the intervals workout ends after the last block")
    func workoutFinishes() throws {
        let progress = IntervalTimeline.progress(of: workout, samples: samples(seconds: 1_000), skips: [], movingSeconds: 1_000)
        // 120 s of warmup, 3 × 100 s of effort, 2 × 60 s of recovery, 60 s of cooldown: 600 s.
        #expect(progress.isFinished && progress.current == nil)
        #expect(progress.spans.count == 7 && progress.spans.last?.endSeconds == 600)
    }

    @Test("the pace of each effort comes from its time and its distance")
    func effortsCarryTheirPace() {
        var points: [RunSegmentSample] = []
        // Warmup at 3 m/s, then 5 m/s: each 400 m effort takes 80 s.
        var meters = 0.0
        for second in 0...700 {
            points.append(RunSegmentSample(seconds: Double(second), meters: meters))
            let speed: Double = second < 120 ? 3 : 5
            meters += speed
        }
        let progress = IntervalTimeline.progress(of: workout, samples: points, skips: [], movingSeconds: 700)
        let efforts = progress.efforts(hasDistance: true)
        #expect(efforts.map(\.repetition) == [1, 2, 3])
        #expect(efforts.map(\.seconds) == [80, 80, 80])
        #expect(efforts.compactMap(\.paceSecondsPerKm) == [200, 200, 200])
    }

    @Test("an effort in progress at the end counts, an effort not started does not")
    func unfinishedEffortCounts() {
        let progress = IntervalTimeline.progress(of: workout, samples: samples(seconds: 150), skips: [], movingSeconds: 150)
        let efforts = progress.efforts(hasDistance: true)
        #expect(efforts == [RunIntervalEffort(repetition: 1, seconds: 30, distanceMeters: 120)])
        #expect(IntervalTimeline.progress(of: workout, samples: [], skips: [], movingSeconds: 150).efforts(hasDistance: false)
            == [RunIntervalEffort(repetition: 1, seconds: 30, distanceMeters: nil)])
    }

    @Test("a timed effort: the countdown follows the moving time")
    func timedEffortCountsDown() throws {
        let timed = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .seconds(90), recoverySeconds: 30, cooldownMinutes: 0)
        let progress = IntervalTimeline.progress(of: timed, samples: [], skips: [], movingSeconds: 100)
        let current = try #require(progress.current)
        #expect(current.block.kind == .recovery && current.block.repetition == 1)
        #expect(progress.remainingSeconds(at: 100) == 20)
        #expect(progress.next == IntervalBlock(kind: .effort, repetition: 2, length: .seconds(90)))
    }
}
