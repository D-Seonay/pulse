import Foundation
import PulseDomain
import PulseRecoveryEngine

extension LiveExercise {
    /// L'objectif du jour d'une série : celui figé au lancement (`LiveSet.goal`, durée comprise pour un exercice tenu), pas la
    /// proposition qui bouge en séance. `nil` sans objectif : premier passage, série ajoutée, échauffement ou dégressive.
    public func goal(of set: LiveSet) -> SetGoal? {
        guard let goal = set.goal else { return nil }
        return SetGoal(setType: set.setType, weightKg: goal.weightKg, reps: tracksDuration ? nil : goal.reps,
                       durationSeconds: tracksDuration ? goal.durationSeconds : nil, loadKind: loadKind)
    }

    /// Vrai pour une série validée qui atteint son objectif du jour : sa ligne porte le 🎯.
    public func reachesGoal(_ set: LiveSet) -> Bool {
        guard set.completedAt != nil, let goal = goal(of: set) else { return false }
        return goal.isReached(weightKg: set.weightKg, reps: tracksDuration ? nil : set.reps,
                              durationSeconds: tracksDuration ? set.durationSeconds : nil, loadKind: loadKind)
    }
}
