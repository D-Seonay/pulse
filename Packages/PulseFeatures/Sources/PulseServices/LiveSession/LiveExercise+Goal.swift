import Foundation
import PulseDomain
import PulseRecoveryEngine

extension LiveExercise {
    /// L'objectif du jour d'une série : sa proposition, tenue en mémoire par la séance (durée comprise pour un exercice tenu).
    /// `nil` sans objectif : échauffement, dégressive, ou charge externe sans charge proposée (premier passage).
    public func goal(of set: LiveSet) -> SetGoal? {
        SetGoal(setType: set.setType, weightKg: set.proposed.weightKg, reps: tracksDuration ? nil : set.proposed.reps,
                durationSeconds: tracksDuration ? set.proposed.durationSeconds : nil, loadKind: loadKind)
    }

    /// Vrai pour une série validée qui atteint son objectif du jour : sa ligne porte le 🎯.
    public func reachesGoal(_ set: LiveSet) -> Bool {
        guard set.completedAt != nil, let goal = goal(of: set) else { return false }
        return goal.isReached(weightKg: set.weightKg, reps: tracksDuration ? nil : set.reps,
                              durationSeconds: tracksDuration ? set.durationSeconds : nil, loadKind: loadKind)
    }
}
