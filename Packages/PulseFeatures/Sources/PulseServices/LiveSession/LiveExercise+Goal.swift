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
    /// Vrai pour un exercice en charge × répétitions : la fiche ne propose l'objectif à long terme qu'ainsi.
    var holdsLongTermGoal: Bool {
        loadKind == .external && !tracksDuration
    }

    /// L'objectif à long terme à figer : celui de la fiche, s'il porte sur charge × répétitions et qu'aucune série de `history`
    /// (les séances d'avant le début de la séance) ne l'a encore atteint. Sinon `nil` : la marque ne se pose qu'à la première
    /// fois. Un objectif fixé après le début est figé lui aussi : seules les séries validées après sa fixation l'atteignent.
    public static func pendingLongTermGoal(_ goal: LongTermGoal?, for exercise: LiveExercise,
                                           history: [WorkoutSession]) -> LongTermGoal? {
        guard let goal, goal.isValid, exercise.holdsLongTermGoal,
              StrengthTrend.goalReachingSet(goal, sessions: history, exercise: exercise.exercise) == nil else { return nil }
        return goal
    }

    /// Vrai pour une série validée qui atteint l'objectif à long terme figé : à au moins sa charge et ses répétitions, et
    /// validée à `completedAt` (l'heure que la séance enregistrera) après la fixation, comme sur la fiche.
    func reachesLongTermGoal(_ set: LiveSet, completedAt: Date?) -> Bool {
        guard let completedAt, let longTermGoal, completedAt >= longTermGoal.setAt else { return false }
        return longTermGoal.isReached(setType: set.setType, weightKg: set.weightKg, reps: set.reps)
    }
}

extension LiveSession {
    /// Les séries qui atteignent pour la première fois l'objectif à long terme de leur exercice : une au plus par exercice,
    /// la première dans l'ordre de la séance, comme la fiche la retrouve une fois la séance enregistrée. Une séance saisie
    /// après coup se lit aux heures qu'elle enregistrera, réparties sur sa durée.
    public var longTermGoalSetIDs: Set<UUID> {
        let spread = pastEndedAt.map(spreadCompletions(until:)) ?? [:]
        var hits: Set<UUID> = []
        var reached: Set<ExerciseReference> = []
        for exercise in exercises where exercise.longTermGoal != nil && !reached.contains(exercise.exercise) {
            guard let hit = exercise.sets.first(where: { set in
                exercise.reachesLongTermGoal(set, completedAt: set.completedAt.map { spread[set.id] ?? $0 })
            }) else { continue }
            hits.insert(hit.id)
            reached.insert(exercise.exercise)
        }
        return hits
    }
}
