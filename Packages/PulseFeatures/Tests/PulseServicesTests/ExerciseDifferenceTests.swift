import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

struct ExerciseDifferenceTests {
    private func info(_ id: String) throws -> ExerciseInfo {
        try #require(ExerciseDirectory(library: .bundled, userExercises: []).info(.content(id: id)))
    }

    @Test func closeGripShiftsTheWorkFromChestToTriceps() throws {
        let difference = ExerciseDifference(from: try info("bench-press-barbell"), to: try info("close-grip-bench-press"))
        #expect(difference.more == [.triceps])
        #expect(difference.less == [.chest])
        #expect(!difference.sameTarget)
        #expect(difference.unilateral == nil && difference.compound == nil)
    }

    @Test func sameMusclesWithOtherEquipmentKeepTheTarget() throws {
        let difference = ExerciseDifference(from: try info("bench-press-barbell"), to: try info("chest-press-machine"))
        #expect(difference.sameTarget)
        #expect(difference == ExerciseDifference(equipment: .guided))
    }

    @Test func equipmentShiftsNameWhatTheSetFeelsLike() throws {
        let bench = try info("bench-press-barbell")
        #expect(ExerciseDifference(from: bench, to: try info("bench-press-dumbbell")).equipment == .independentArms)
        #expect(ExerciseDifference(from: try info("pec-deck-machine"), to: try info("cable-crossover")).equipment == .constantTension)
        #expect(ExerciseDifference(from: try info("chest-press-machine"), to: bench).equipment == .freeWeight)
        #expect(ExerciseDifference(from: try info("back-squat-barbell"), to: try info("goblet-squat")).equipment == nil)
        #expect(ExerciseDifference(from: bench, to: try info("close-grip-bench-press")).equipment == nil)
    }

    @Test func unilateralAndIsolationChangesAreReportedBothWays() {
        let base = ExerciseInfo(content: Exercise(
            id: "a", name: LocalizedText(fr: "A"), primaryMuscles: [.quads], secondaryMuscles: [], equipment: .barbell,
            pattern: .squat, region: .lower, isCompound: true, isUnilateral: false, loadKind: .external, defaultIncrementKg: 2.5,
            defaultRestSeconds: 120, cues: LocalizedList(fr: []), mistakes: LocalizedList(fr: []), alternatives: []))
        var other = base
        other.isUnilateral = true
        other.isCompound = false
        let forward = ExerciseDifference(from: base, to: other)
        #expect(forward.unilateral == true && forward.compound == false)
        let backward = ExerciseDifference(from: other, to: base)
        #expect(backward.unilateral == false && backward.compound == true)
    }
}
