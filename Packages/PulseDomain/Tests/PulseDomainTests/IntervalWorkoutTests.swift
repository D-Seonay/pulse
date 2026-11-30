import Foundation
@testable import PulseDomain
import Testing

@Suite("Fractionné guidé : structure et blocs")
struct IntervalWorkoutTests {
    @Test("échauffement, N × (effort puis récup) et retour au calme, sans récup après le dernier effort")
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

    @Test("un échauffement, une récup ou un retour au calme à zéro disparaissent")
    func zeroLengthBlocksAreDropped() {
        let workout = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .seconds(60), recoverySeconds: 0, cooldownMinutes: 0)
        #expect(workout.blocks == [
            IntervalBlock(kind: .effort, repetition: 1, length: .seconds(60)),
            IntervalBlock(kind: .effort, repetition: 2, length: .seconds(60))
        ])
    }

    @Test("les valeurs hors bornes sont ramenées dans les règles")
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

    @Test("le fractionné proposé par défaut : 10 min, 6 × 400 m récup 1 min 30, 10 min")
    func standardWorkout() {
        #expect(IntervalWorkout.standard == IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .meters(400),
                                                            recoverySeconds: 90, cooldownMinutes: 10))
    }

    @Test("la longueur d'un effort s'écrit en JSON lisible et se relit")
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

    @Test("l'allure d'un effort se calcule sur sa distance, à partir de 50 m")
    func effortPace() {
        #expect(RunIntervalEffort(repetition: 1, seconds: 92, distanceMeters: 400).paceSecondsPerKm == 230)
        #expect(RunIntervalEffort(repetition: 2, seconds: 30, distanceMeters: 40).paceSecondsPerKm == nil)
        #expect(RunIntervalEffort(repetition: 3, seconds: 60, distanceMeters: nil).paceSecondsPerKm == nil)
    }

    @Test("le jour de course, le départ, le brouillon et le tracé portent le fractionné")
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

    @Test("un brouillon d'avant le fractionné se relit sans blocs passés")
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

    @Test("un geste « Bloc suivant » s'écrit avec son bloc ; ceux des premiers brouillons, sans bloc, se relisent")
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

    @Test("la durée estimée : échauffement, efforts, récupérations et retour au calme ; un effort en distance à 6 min/km")
    func estimatedDuration() {
        // 600 + 6 × 144 (400 m à 6 min/km) + 5 × 90 + 600 = 2 514 s, soit 42 min.
        #expect(IntervalWorkout.standard.estimatedSeconds() == 2_514)
        #expect(IntervalWorkout.standard.estimatedMinutes() == 42)
        #expect(IntervalWorkout.standard.estimatedSeconds(paceSecondsPerKm: 300) == 2_514 - 6 * 24)
        let timed = IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .seconds(1_200), recoverySeconds: 0, cooldownMinutes: 10)
        #expect(timed.estimatedMinutes() == 40)
        #expect(IntervalWorkout.referencePaceSecondsPerKm == 360)
    }
}
