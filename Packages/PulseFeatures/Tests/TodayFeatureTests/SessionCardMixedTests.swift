import Foundation
import PulseContent
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing
@testable import TodayFeature

/// The « Séance du jour » card of a mixed day.
struct SessionCardMixedTests {
    private var directory: ExerciseDirectory { ExerciseDirectory(library: ContentLibrary.bundled, userExercises: []) }

    private func recovery(_ score: Double) -> DailyRecovery {
        let now = TodayClock.date("2026-11-02T08:00")
        return DailyRecovery(day: TodayClock.date("2026-11-02T00:00"), score: score, category: RecoveryCategory(score: score),
                             isEstimated: false, calibration: .ready, createdAt: now, updatedAt: now)
    }

    private func strength(_ state: SessionCardState) -> StrengthCard? {
        if case .strength(let card) = state { return card }
        Issue.record("A strength card was expected, got \(state)")
        return nil
    }

    /// A mixed day is described by its circuit, never by its fallback stations: steps, estimated time and run distance; no
    /// sets, no RPE and no muscle map.
    @Test func aMixedDayCardSummarizesItsCircuit() throws {
        var mixed = RoutineDay(order: 0, name: "Course + stations", kind: .strength,
                               exercises: [RoutineExercise(order: 0, exercise: .content(id: "wall-ball"), sets: 4, repsMin: 8,
                                                           repsMax: 12, targetRPE: 8, restSeconds: 90)])
        mixed.mixedCircuit = MixedCircuit(rounds: 4, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000)),
                                                             MixedStep(exerciseID: "wall-ball", target: .reps(25))])
        let scored = recovery(80)
        let session = TodaySession(plannedDay: .strength(mixed), recovery: scored)
        let card = try #require(strength(SessionCardState.make(session: session, score: .scored(scored), directory: directory)))
        #expect(card.summary.mixedStepCount == 8)
        #expect(card.summary.estimatedMinutes == 40)
        #expect(card.summary.muscleWeights.isEmpty && card.summary.topMuscles.isEmpty && card.summary.maxRPE == 0)
        #expect(card.summary.statsText == "8 étapes · ~ 40 min · 4 km de course")
        #expect(card.summary.spokenText == "8 étapes, environ 40 minutes, 4 km de course")
        AppLanguage.inEnglish {
            #expect(card.summary.statsText == "8 steps · ~40 min · 4 km of running")
        }
    }
}
