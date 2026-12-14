import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// The cardio machines (treadmill, rower, bikes…): timed sets with no load column, one 10–20 min set by default, and no
/// automatic progression — Pulse repeats the last duration instead of adding a weight vest.
struct CardioMachineTests {
    private typealias Fix = LiveFixtures
    private let treadmill = ExerciseReference.content(id: "treadmill")
    private let bike = ExerciseReference.content(id: "stationary-bike")

    @Test func anAddedCardioMachineGetsOneTimedSetWithoutLoad() {
        let added = LiveSessionPlanner.exercise(treadmill, directory: Fix.directory, history: [], settings: nil,
                                                profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true))
        #expect(added.tracksDuration && !added.showsLoad && added.loadKind == .bodyweight)
        #expect(added.sets.map(\.proposed.durationSeconds) == [600])
        #expect(added.sets.allSatisfy { $0.proposed.weightKg == nil && $0.proposed.reps == nil && $0.setType == .working })
        #expect(added.warmupPlan == nil)
    }

    @Test func aCardioMachineRepeatsItsLastDurationWithoutAddingALoad() {
        let history = [Fix.done(treadmill, nil, nil, seconds: 1_500)]
        let day = Fix.day([Fix.exercise(treadmill, sets: 1, reps: 900...1_500)])
        let session = Fix.session(Fix.launch(day, nil), history: [treadmill: history])
        let exercise = session.exercises[0]
        #expect(!exercise.showsLoad)
        #expect(exercise.sets.map(\.proposed.durationSeconds) == [1_500])
        #expect(exercise.sets.allSatisfy { $0.proposed.weightKg == nil && !$0.proposed.isIncrease })
        #expect(exercise.loadDrop == nil)
    }

    @Test func strengthAndHoldExercisesStillShowTheirLoadColumn() {
        let session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench), Fix.exercise(Fix.plank, order: 1, reps: 30...60)]), nil))
        #expect(session.exercises.allSatisfy { $0.showsLoad })
    }

    @Test func aSessionSavedBeforeCardioMachinesStillShowsTheLoad() throws {
        let exercise = LiveExercise(exercise: Fix.bench, name: "x", loadKind: .external, tracksDuration: false, isBarbell: true,
                                    incrementKg: 2.5, restSeconds: 90, sets: [])
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(exercise)) as? [String: Any])
        json["tracksLoad"] = nil
        let decoded = try JSONDecoder().decode(LiveExercise.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.tracksLoad == nil && decoded.showsLoad)
    }

    @Test func replacingACardioMachineKeepsTheRemainingDuration() throws {
        let day = Fix.day([Fix.exercise(treadmill, sets: 1, reps: 1_200...1_500)])
        let session = Fix.session(Fix.launch(day, nil))
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: bike, reason: .machineBusy, directory: Fix.directory, history: [], settings: nil,
            profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true)))
        #expect(!replacement.showsLoad && replacement.tracksDuration)
        #expect(replacement.sets.map(\.proposed.durationSeconds) == [1_200])
    }

    @Test func replacingRepetitionsWithACardioMachineTakesTheMachineDefault() throws {
        let session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil))
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: treadmill, reason: .other, directory: Fix.directory, history: [], settings: nil,
            profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true)))
        #expect(replacement.sets.map(\.proposed.durationSeconds) == [600])
    }

    @Test func replacingAHoldKeepsItsSeconds() throws {
        let sidePlank = ExerciseReference.content(id: "side-plank")
        let session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.plank, sets: 2, reps: 40...60)]), nil))
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: sidePlank, reason: .other, directory: Fix.directory, history: [], settings: nil,
            profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true)))
        #expect(replacement.sets.map(\.proposed.durationSeconds) == [40, 40])
    }

    @Test func aCardioMachineEntersARoutineAsOneSetOfTenToTwentyMinutes() {
        let day = RoutineEditor.add([treadmill, Fix.plank, Fix.bench], to: Fix.day([]), directory: Fix.directory)
        let targets = day.exercises.map { [$0.sets, $0.repsMin, $0.repsMax] }
        #expect(targets == [[1, 600, 1_200], [3, 30, 60], [3, 8, 12]])
        #expect(day.exercises.allSatisfy { RoutineRules.issues(in: $0, tracksDuration: $0.exercise != Fix.bench).isEmpty })
    }

    @Test func aRoutineAcceptsCardioUpToNinetyMinutes() {
        let long = Fix.exercise(treadmill, sets: 1, reps: 2_400...5_400)
        let tooLong = Fix.exercise(treadmill, sets: 1, reps: 2_400...6_000)
        #expect(RoutineRules.issues(in: long, tracksDuration: true).isEmpty)
        #expect(RoutineRules.issues(in: tooLong, tracksDuration: true) == [.reps])
    }

    @Test func durationRangesReadInMinutesWhenTheyAreWholeMinutes() {
        #expect(SetDurationText.range(min: 600, max: 1_200) == "10\u{2013}20 min")
        #expect(SetDurationText.range(min: 1_200, max: 1_200) == "20 min")
        #expect(SetDurationText.range(min: 30, max: 60) == "30\u{2013}60 s")
        #expect(SetDurationText.range(min: 45, max: 45) == "45 s")
        #expect(SetDurationText.range(min: 1_195, max: 1_500) == "1195\u{2013}1500 s")
    }
}
