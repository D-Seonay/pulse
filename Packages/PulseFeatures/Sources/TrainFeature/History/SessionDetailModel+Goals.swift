import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The goals of the day of a past session: the count of exercises reached and, set by set, ✓ or what was aimed for.
extension SessionDetailModel {
    /// « Objectifs atteints : 4/5 exercices »; `nil` without any exercise that has a goal.
    public var goalsText: String? {
        TrainText.goals(goalTally)
    }

    /// The exercises of the session that reached their goal out of those that had one.
    var goalTally: GoalTally {
        session.map { SessionGoals.tally(of: $0.sets, loadKind: directory.loadKind(of:)) } ?? GoalTally()
    }

    /// ✓ for a reached goal; for a missed goal, what was aimed for, written like a set (« 80 × 10 »).
    static func goal(of set: WorkoutSet, loadKind: LoadKind) -> SessionSetGoal? {
        guard let outcome = SetGoal.outcome(of: set, loadKind: loadKind) else { return nil }
        guard !outcome.isReached else { return .reached }
        let target = WorkoutSet(order: set.order, exercise: set.exercise, exerciseName: set.exerciseName, setType: set.setType,
                                actualWeightKg: outcome.goal.weightKg, actualReps: outcome.goal.reps)
        return .missed(target: text(of: target), spokenTarget: TrainText.spokenSet(of: target, loadKind: loadKind))
    }
}
