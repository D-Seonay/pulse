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

// MARK: - Objectif à long terme

extension LiveExercise {
    /// L'objectif à long terme à figer au lancement d'une séance commencée à `start` : celui de la fiche, s'il porte sur
    /// charge × répétitions (la fiche ne le propose qu'ainsi), qu'il a été fixé avant la séance et qu'aucune série de
    /// `history` ne l'a encore atteint. Sinon `nil` : la marque ne se pose qu'à la première fois.
    public static func pendingLongTermGoal(_ goal: LongTermGoal?, for exercise: LiveExercise, history: [WorkoutSession],
                                           start: Date) -> LongTermGoal? {
        guard let goal, goal.isValid, goal.setAt <= start, exercise.loadKind == .external, !exercise.tracksDuration,
              StrengthTrend.goalReachingSet(goal, sessions: history, exercise: exercise.exercise) == nil else { return nil }
        return goal
    }

    /// Vrai pour une série validée qui atteint l'objectif à long terme figé, à au moins sa charge et ses répétitions.
    func reachesLongTermGoal(_ set: LiveSet) -> Bool {
        guard set.completedAt != nil, let longTermGoal else { return false }
        return longTermGoal.isReached(setType: set.setType, weightKg: set.weightKg, reps: set.reps)
    }
}

extension LiveSession {
    /// Les séries qui atteignent pour la première fois l'objectif à long terme de leur exercice : une au plus par exercice,
    /// la première dans l'ordre de la séance, comme la fiche la retrouve une fois la séance enregistrée.
    public var longTermGoalSetIDs: Set<UUID> {
        var hits: Set<UUID> = []
        var reached: Set<ExerciseReference> = []
        for exercise in exercises where exercise.longTermGoal != nil && !reached.contains(exercise.exercise) {
            guard let hit = exercise.sets.first(where: exercise.reachesLongTermGoal) else { continue }
            hits.insert(hit.id)
            reached.insert(exercise.exercise)
        }
        return hits
    }
}
