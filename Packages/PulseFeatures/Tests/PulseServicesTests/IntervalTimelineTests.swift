import Foundation
import PulseDomain
import Testing

@testable import PulseServices

@Suite("Fractionné guidé : avancement bloc par bloc")
struct IntervalTimelineTests {
    /// 2 min d'échauffement, 3 × 400 m avec 60 s de récupération, 1 min de retour au calme.
    private let workout = IntervalWorkout(warmupMinutes: 2, repetitions: 3, effort: .meters(400), recoverySeconds: 60,
                                          cooldownMinutes: 1)

    /// Un point par seconde à `speed` m/s, de 0 à `seconds`.
    private func samples(seconds: Int, speed: Double = 4) -> [RunSegmentSample] {
        (0...seconds).map { RunSegmentSample(seconds: Double($0), meters: Double($0) * speed) }
    }

    @Test("au départ, le premier bloc est en cours")
    func firstBlockAtStart() throws {
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [], movingSeconds: 0)
        let current = try #require(progress.current)
        #expect(current.index == 0 && current.block.kind == .warmup && current.startSeconds == 0)
        #expect(progress.blockCount == 7 && progress.repetitions == 3 && !progress.isFinished)
    }

    @Test("un bloc en temps se termine à sa durée, en temps en mouvement")
    func timeBlockEndsAtItsDuration() throws {
        let before = IntervalTimeline.progress(of: workout, samples: samples(seconds: 119), skips: [], movingSeconds: 119)
        #expect(before.current?.index == 0)
        let after = IntervalTimeline.progress(of: workout, samples: samples(seconds: 120), skips: [], movingSeconds: 120)
        let current = try #require(after.current)
        #expect(current.index == 1 && current.block == IntervalBlock(kind: .effort, repetition: 1, length: .meters(400)))
        #expect(current.startSeconds == 120 && current.startMeters == 480)
    }

    @Test("un bloc en distance se termine quand la distance est couverte, à l'instant interpolé")
    func distanceBlockEndsWhenCovered() throws {
        // Échauffement jusqu'à 120 s (480 m) ; l'effort de 400 m finit à 880 m, soit 220 s à 4 m/s.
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

    @Test("interpolation entre deux points espacés")
    func distanceIsInterpolatedBetweenSparsePoints() throws {
        let sparse = [RunSegmentSample(seconds: 0, meters: 0), RunSegmentSample(seconds: 100, meters: 300),
                      RunSegmentSample(seconds: 200, meters: 700)]
        let simple = IntervalWorkout(warmupMinutes: 0, repetitions: 1, effort: .meters(500), recoverySeconds: 0, cooldownMinutes: 0)
        let progress = IntervalTimeline.progress(of: simple, samples: sparse, skips: [], movingSeconds: 200)
        // 500 m sont atteints à mi-chemin entre 300 m (100 s) et 700 m (200 s).
        #expect(progress.spans.first?.endSeconds == 150)
        #expect(progress.isFinished && progress.current == nil)
    }

    @Test("sans distance, un bloc en distance ne se termine pas tout seul")
    func distanceBlockWaitsWithoutLocation() {
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [], movingSeconds: 900)
        #expect(progress.current?.index == 1)
        #expect(progress.remainingMeters == nil)
    }

    @Test("« Bloc suivant » termine le bloc en cours à l'instant du geste, une fois")
    func skipEndsTheCurrentBlock() throws {
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [30, 200], movingSeconds: 250)
        // L'échauffement s'arrête à 30 s ; l'effort, sans distance, à 200 s ; la récupération court depuis 200 s.
        #expect(progress.spans.map(\.endSeconds) == [30, 200, nil])
        let current = try #require(progress.current)
        #expect(current.block.kind == .recovery && current.startSeconds == 200)
        #expect(progress.remainingSeconds(at: 250) == 10)
    }

    @Test("un geste fait pendant un bloc déjà fini par sa durée ne saute pas le suivant")
    func staleSkipIsIgnored() {
        // Un geste à 10 s : l'échauffement finit là. Le second, au même instant, tombe au début de l'effort : il n'a rien à passer.
        let progress = IntervalTimeline.progress(of: workout, samples: [], skips: [10, 10], movingSeconds: 20)
        #expect(progress.current?.index == 1)
    }

    @Test("le fractionné se termine après le dernier bloc")
    func workoutFinishes() throws {
        let progress = IntervalTimeline.progress(of: workout, samples: samples(seconds: 1_000), skips: [], movingSeconds: 1_000)
        // 120 s d'échauffement, 3 × 100 s d'effort, 2 × 60 s de récupération, 60 s de retour au calme : 600 s.
        #expect(progress.isFinished && progress.current == nil)
        #expect(progress.spans.count == 7 && progress.spans.last?.endSeconds == 600)
    }

    @Test("l'allure de chaque effort vient de son temps et de sa distance")
    func effortsCarryTheirPace() {
        var points: [RunSegmentSample] = []
        // Échauffement à 3 m/s, puis 5 m/s : chaque effort de 400 m prend 80 s.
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

    @Test("un effort en cours à la fin compte, un effort pas commencé non")
    func unfinishedEffortCounts() {
        let progress = IntervalTimeline.progress(of: workout, samples: samples(seconds: 150), skips: [], movingSeconds: 150)
        let efforts = progress.efforts(hasDistance: true)
        #expect(efforts == [RunIntervalEffort(repetition: 1, seconds: 30, distanceMeters: 120)])
        #expect(IntervalTimeline.progress(of: workout, samples: [], skips: [], movingSeconds: 150).efforts(hasDistance: false)
            == [RunIntervalEffort(repetition: 1, seconds: 30, distanceMeters: nil)])
    }

    @Test("un effort en temps : le compte à rebours suit le temps en mouvement")
    func timedEffortCountsDown() throws {
        let timed = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .seconds(90), recoverySeconds: 30, cooldownMinutes: 0)
        let progress = IntervalTimeline.progress(of: timed, samples: [], skips: [], movingSeconds: 100)
        let current = try #require(progress.current)
        #expect(current.block.kind == .recovery && current.block.repetition == 1)
        #expect(progress.remainingSeconds(at: 100) == 20)
        #expect(progress.next == IntervalBlock(kind: .effort, repetition: 2, length: .seconds(90)))
    }
}
