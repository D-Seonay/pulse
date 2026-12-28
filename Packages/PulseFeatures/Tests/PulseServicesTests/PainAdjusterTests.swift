import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

/// The day's session without the exercises that work a painful area (#245): replaced when the content has a replacement,
/// removed otherwise, the saved program left intact.
struct PainAdjusterTests {
    private typealias Fix = LiveFixtures
    private let fly = ExerciseReference.content(id: "dumbbell-fly")
    private let overheadPress = ExerciseReference.content(id: "overhead-press-barbell")
    private let triceps = ExerciseReference.content(id: "triceps-pushdown-cable")

    private func adjust(_ day: RoutineDay, active: Set<PainArea>, avoiding: Set<PainArea> = [],
                        equipment: EquipmentAccess = .fullGym) -> (day: RoutineDay, changes: [PainChange]) {
        PainAdjuster.adjust(day, activeAreas: active, avoiding: avoiding, equipment: equipment, library: .bundled)
    }

    @Test func aRiskyExerciseIsReplacedAndOneWithoutReplacementRemoved() throws {
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(fly, order: 1), Fix.exercise(overheadPress, order: 2)])
        let adjusted = adjust(day, active: [.shoulders])
        // The ones set aside from the one set aside (overhead presses) all work the shoulder: the overhead press goes.
        #expect(adjusted.day.exercises.map(\.exercise) == [Fix.bench, .content(id: "pec-deck-machine")])
        #expect(adjusted.day.exercises.map(\.order) == [0, 1])
        #expect(adjusted.day.exercises[1].id == day.exercises[1].id && adjusted.day.id == day.id)
        #expect(adjusted.changes == [
            PainChange(exercise: fly, kind: .replaced(by: .content(id: "pec-deck-machine")), area: .shoulders),
            PainChange(exercise: overheadPress, kind: .removed, area: .shoulders)
        ])
    }

    @Test func theReplacementSkipsWhatIsAlreadyInTheDay() {
        let day = Fix.day([Fix.exercise(.content(id: "pec-deck-machine"), order: 0), Fix.exercise(fly, order: 1)])
        let replaced = adjust(day, active: [.shoulders]).day.exercises.map(\.exercise)
        #expect(replaced.first == .content(id: "pec-deck-machine") && replaced.count == 2)
        #expect(replaced[1] != .content(id: "pec-deck-machine") && replaced[1] != fly)
    }

    @Test func onlyTheActiveEpisodesSetAnExerciseAside() {
        // A profile pain alone removes nothing: it already settled the adoption, the kept exercise stays.
        let day = Fix.day([Fix.exercise(fly)])
        let untouched = adjust(day, active: [], avoiding: [.shoulders])
        #expect(untouched.day == day && untouched.changes.isEmpty)
        #expect(adjust(day, active: [.knees]).changes.isEmpty)
    }

    @Test func aSupersetLeftAloneIsUndone() {
        let day = Fix.day([Fix.exercise(triceps, order: 0, superset: 1), Fix.exercise(overheadPress, order: 1, superset: 1),
                           Fix.exercise(Fix.bench, order: 2)])
        let adjusted = adjust(day, active: [.shoulders])
        #expect(adjusted.day.exercises.map(\.exercise) == [triceps, Fix.bench])
        #expect(adjusted.day.exercises.allSatisfy { $0.supersetGroup == nil })
    }

    @Test func aRunIsLeftAsIs() {
        var run = Fix.day([], name: "Course")
        run.kind = .run
        #expect(adjust(run, active: [.knees]).day == run)
    }

    @Test func painLeavesAMixedDay() {
        var day = Fix.day([Fix.exercise(fly, order: 0), Fix.exercise(overheadPress, order: 1)])
        day.mixedCircuit = MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000)),
                                              MixedStep(exerciseID: "sled-push", target: .meters(50))])
        let adjusted = adjust(day, active: [.shoulders])
        #expect(adjusted.day == day && adjusted.changes.isEmpty)
    }
}
