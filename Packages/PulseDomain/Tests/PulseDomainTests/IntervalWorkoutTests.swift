import Foundation
@testable import PulseDomain
import Testing

@Suite("Guided intervals: structure and blocks")
struct IntervalWorkoutTests {
    @Test("warm-up, N × (effort then recovery) and cool-down, with no recovery after the last effort")
    func blocksFollowTheWorkout() {
        let workout = IntervalWorkout(warmupMinutes: 10, repetitions: 3, effort: .meters(400), recoverySeconds: 90,
                                      cooldownMinutes: 5)
        #expect(workout.blocks == [
            IntervalBlock(kind: .warmup, repetition: 0, length: .seconds(600)),
            IntervalBlock(kind: .effort, repetition: 1, length: .meters(400)),
            IntervalBlock(kind: .recovery, repetition: 1, length: .seconds(90)),
            IntervalBlock(kind: .effort, repetition: 2, length: .meters(400)),
            IntervalBlock(kind: .recovery, repetition: 2, length: .seconds(90)),
            IntervalBlock(kind: .effort, repetition: 3, length: .meters(400)),
            IntervalBlock(kind: .cooldown, repetition: 0, length: .seconds(300))
        ])
    }

    @Test("a warm-up, recovery or cool-down of zero disappears")
    func zeroLengthBlocksAreDropped() {
        let workout = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .seconds(60), recoverySeconds: 0, cooldownMinutes: 0)
        #expect(workout.blocks == [
            IntervalBlock(kind: .effort, repetition: 1, length: .seconds(60)),
            IntervalBlock(kind: .effort, repetition: 2, length: .seconds(60))
        ])
    }

    @Test("out-of-range values are brought back within the rules")
    func valuesAreClamped() {
        let workout = IntervalWorkout(warmupMinutes: -5, repetitions: 0, effort: .meters(5), recoverySeconds: -10,
                                      cooldownMinutes: 500).clamped
        #expect(workout.warmupMinutes == 0)
        #expect(workout.repetitions == IntervalWorkout.repetitionRange.lowerBound)
        #expect(workout.effort == .meters(IntervalWorkout.effortMetersRange.lowerBound))
        #expect(workout.recoverySeconds == 0)
        #expect(workout.cooldownMinutes == IntervalWorkout.warmupMinutesRange.upperBound)
        #expect(IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .seconds(5_000), recoverySeconds: 90,
                                cooldownMinutes: 10).clamped.effort == .seconds(IntervalWorkout.effortSecondsRange.upperBound))
    }

    @Test("the default suggested intervals workout: 10 min, 6 × 400 m recovery 1 min 30, 10 min")
    func standardWorkout() {
        #expect(IntervalWorkout.standard == IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .meters(400),
                                                            recoverySeconds: 90, cooldownMinutes: 10))
    }

    @Test("the length of an effort is written as readable JSON and decodes back")
    func lengthRoundTripsThroughReadableJSON() throws {
        let workout = IntervalWorkout.standard
        let data = try JSONEncoder().encode(workout)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect((object["effort"] as? [String: Int]) == ["meters": 400])
        #expect(try JSONDecoder().decode(IntervalWorkout.self, from: data) == workout)
        let timed = try JSONEncoder().encode(IntervalLength.seconds(90))
        #expect(String(bytes: timed, encoding: .utf8) == #"{"seconds":90}"#)
        #expect(try JSONDecoder().decode(IntervalLength.self, from: timed) == .seconds(90))
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(IntervalLength.self, from: Data("{}".utf8)) }
    }

    @Test("the pace of an effort is computed over its distance, from 50 m")
    func effortPace() {
        #expect(RunIntervalEffort(repetition: 1, seconds: 92, distanceMeters: 400).paceSecondsPerKm == 230)
        #expect(RunIntervalEffort(repetition: 2, seconds: 30, distanceMeters: 40).paceSecondsPerKm == nil)
        #expect(RunIntervalEffort(repetition: 3, seconds: 60, distanceMeters: nil).paceSecondsPerKm == nil)
    }

    @Test("on run day, the start, the draft and the track carry the intervals")
    func runTypesCarryIntervals() throws {
        let day = RoutineDay(order: 0, name: "Fractionné", kind: .run, runType: .intervals, runIntervals: .standard)
        #expect(day.runIntervals == .standard)
        let launch = RunLaunch(title: "Fractionné", runType: .intervals, intervals: .standard)
        let draft = RunDraft(sessionID: UUID(), launch: launch, startedAt: Date(timeIntervalSince1970: 1_000),
                             intervalSkips: [RunIntervalSkip(blockIndex: 1, seconds: 120)], updatedAt: Date(timeIntervalSince1970: 1_200))
        #expect(try JSONDecoder().decode(RunDraft.self, from: JSONEncoder().encode(draft)) == draft)
        let track = RunTrack(id: UUID(), points: [], splits: [], intervalEfforts: [RunIntervalEffort(repetition: 1, seconds: 90,
                                                                                                     distanceMeters: 400)],
                             createdAt: .distantPast, updatedAt: .distantPast)
        #expect(try JSONDecoder().decode(RunTrack.self, from: JSONEncoder().encode(track)) == track)
    }

    @Test("a draft from before the intervals decodes without past blocks")
    func draftWithoutSkipsStillDecodes() throws {
        let draft = RunDraft(sessionID: UUID(), launch: RunLaunch(title: "Footing"), startedAt: Date(timeIntervalSince1970: 1_000),
                             updatedAt: Date(timeIntervalSince1970: 1_010))
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        object["intervalSkips"] = nil
        var launch = try #require(object["launch"] as? [String: Any])
        launch["intervals"] = nil
        object["launch"] = launch
        let decoded = try JSONDecoder().decode(RunDraft.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded == draft)
        #expect(decoded.intervalSkips.isEmpty && decoded.launch.intervals == nil)
    }

    @Test("a « Bloc suivant » gesture is written with its block; those from the first drafts, without a block, decode")
    func skipsKeepTheirBlock() throws {
        let skip = RunIntervalSkip(blockIndex: 3, seconds: 95.5)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(bytes: try encoder.encode(skip), encoding: .utf8) == #"{"block":3,"seconds":95.5}"#)
        #expect(try JSONDecoder().decode(RunIntervalSkip.self, from: Data(#"{"block":3,"seconds":95.5}"#.utf8)) == skip)
        let draft = RunDraft(sessionID: UUID(), launch: RunLaunch(title: "Fractionné", intervals: .standard),
                             startedAt: Date(timeIntervalSince1970: 1_000), updatedAt: Date(timeIntervalSince1970: 1_010))
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        object["intervalSkips"] = [20, 75.5]
        let decoded = try JSONDecoder().decode(RunDraft.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.intervalSkips == [RunIntervalSkip(blockIndex: nil, seconds: 20), RunIntervalSkip(blockIndex: nil, seconds: 75.5)])
    }

    @Test("the estimated duration: warm-up, efforts, recoveries and cool-down; a distance effort at 6 min/km")
    func estimatedDuration() {
        // 600 + 6 × 144 (400 m at 6 min/km) + 5 × 90 + 600 = 2,514 s, that is 42 min.
        #expect(IntervalWorkout.standard.estimatedSeconds() == 2_514)
        #expect(IntervalWorkout.standard.estimatedMinutes() == 42)
        #expect(IntervalWorkout.standard.estimatedSeconds(paceSecondsPerKm: 300) == 2_514 - 6 * 24)
        let timed = IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .seconds(1_200), recoverySeconds: 0, cooldownMinutes: 10)
        #expect(timed.estimatedMinutes() == 40)
        #expect(IntervalWorkout.referencePaceSecondsPerKm == 360)
    }
}
