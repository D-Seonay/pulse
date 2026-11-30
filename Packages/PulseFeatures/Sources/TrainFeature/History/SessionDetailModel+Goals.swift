import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Les objectifs du jour d'une séance passée : le compte des exercices atteints et, série par série, ✓ ou ce qui était visé.
extension SessionDetailModel {
    /// « Objectifs atteints : 4/5 exercices » ; `nil` sans exercice qui ait un objectif.
    public var goalsText: String? {
        TrainText.goals(goalTally)
    }

    /// Les exercices de la séance qui ont atteint leur objectif sur ceux qui en avaient un.
    var goalTally: GoalTally {
        session.map { SessionGoals.tally(of: $0.sets, loadKind: directory.loadKind(of:)) } ?? GoalTally()
    }

    /// ✓ pour un objectif atteint ; pour un objectif manqué, ce qui était visé, écrit comme une série (« 80 × 10 »).
    static func goal(of set: WorkoutSet, loadKind: LoadKind) -> SessionSetGoal? {
        guard let outcome = SetGoal.outcome(of: set, loadKind: loadKind) else { return nil }
        guard !outcome.isReached else { return .reached }
        let target = WorkoutSet(order: set.order, exercise: set.exercise, exerciseName: set.exerciseName, setType: set.setType,
                                actualWeightKg: outcome.goal.weightKg, actualReps: outcome.goal.reps)
        return .missed(target: text(of: target), spokenTarget: TrainText.spokenSet(of: target, loadKind: loadKind))
    }
}
