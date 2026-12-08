import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// La semaine d'intensification d'un bloc (#247) : RPE visé + 0,5, plafonné à 9, séries inchangées.
struct BlockAdjusterTests {
    private func day(rpes: [Double], kind: RoutineDayKind = .strength) -> RoutineDay {
        let exercises = rpes.enumerated().map { index, rpe in
            RoutineExercise(order: index, exercise: .content(id: "exercise-\(index)"), sets: 3 + index, repsMin: 6, repsMax: 10,
                            targetRPE: rpe, restSeconds: 120)
        }
        return RoutineDay(order: 0, name: "Force", kind: kind, exercises: exercises)
    }

    @Test func raisesTheTargetRPEByHalfAPointUpToNine() {
        let original = day(rpes: [7, 8.5, 8.8, 9, 9.5])
        let adjusted = BlockAdjuster.intensify(original)
        #expect(adjusted.day.exercises.map(\.targetRPE) == [7.5, 9, 9, 9, 9.5])
        #expect(adjusted.day.exercises.map(\.sets) == original.exercises.map(\.sets))
        #expect(adjusted.day.exercises.map(\.restSeconds) == original.exercises.map(\.restSeconds))
        #expect(adjusted.day.exercises.map(\.id) == original.exercises.map(\.id))
        #expect(adjusted.adjustments == [BlockAdjuster.intensificationAdjustment])
        #expect(adjusted.removedSets == 0)
    }

    @Test func saysNothingWhenNoRPECanRise() {
        let original = day(rpes: [9, 9.5])
        #expect(BlockAdjuster.intensify(original) == AdjustedSession(day: original))
    }

    @Test func leavesARunDayUntouched() {
        let run = RoutineDay(order: 0, name: "Endurance", kind: .run, runType: .easy, runTargetMinutes: 45)
        #expect(BlockAdjuster.intensify(run) == AdjustedSession(day: run))
    }

    @Test func fatigueStillCapsTheIntensifiedRPE() {
        // Le score du jour s'applique par-dessus : une fatigue modérée ramène le RPE relevé à 7,5.
        let intensified = BlockAdjuster.intensify(day(rpes: [8, 8.5])).day
        let adjusted = SessionAdjuster.adjust(intensified, category: .moderateFatigue)
        #expect(adjusted.day.exercises.allSatisfy { $0.targetRPE == SessionAdjuster.fatigueRPECap })
    }

    @Test func plannedDeloadIsTheSameDeload() {
        #expect(DeloadAdjuster.plannedAdjustment.kind == .deload)
        #expect(DeloadAdjuster.plannedAdjustment.value == DeloadAdjuster.adjustment.value)
        #expect(WorkoutSession.isDeloaded(applied: [DeloadAdjuster.plannedAdjustment]))
    }
}
