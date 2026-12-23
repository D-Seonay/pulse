import Foundation
import PulseDomain
import PulseRecoveryEngine

extension LiveExercise {
    /// The day's goal for a set: the one frozen at launch (`LiveSet.goal`, duration included for a held exercise), not the
    /// proposal that moves during the session. `nil` without a goal: first time, added set, warm-up or drop set.
    public func goal(of set: LiveSet) -> SetGoal? {
        guard let goal = set.goal else { return nil }
        return SetGoal(setType: set.setType, weightKg: goal.weightKg, reps: tracksDuration ? nil : goal.reps,
                       durationSeconds: tracksDuration ? goal.durationSeconds : nil, loadKind: loadKind)
    }

    /// True for a validated set that reaches its goal of the day: its row carries the 🎯.
    public func reachesGoal(_ set: LiveSet) -> Bool {
        guard set.completedAt != nil, let goal = goal(of: set) else { return false }
        return goal.isReached(weightKg: set.weightKg, reps: tracksDuration ? nil : set.reps,
                              durationSeconds: tracksDuration ? set.durationSeconds : nil, loadKind: loadKind)
    }
}

// MARK: - Long-term goal

extension LiveExercise {
    /// True for an exercise in load × reps: the detail screen only offers the long-term goal that way.
    var holdsLongTermGoal: Bool {
        loadKind == .external && !tracksDuration
    }

    /// The long-term goal to freeze: the one from the detail screen, if it is on load × reps and no set of `history` (the
    /// sessions before the start of the session) has reached it yet. Otherwise `nil`: the mark is only set the first time. A
    /// goal set after the start is frozen too: only sets validated after it was set can reach it.
    public static func pendingLongTermGoal(_ goal: LongTermGoal?, for exercise: LiveExercise,
                                           history: [WorkoutSession]) -> LongTermGoal? {
        guard let goal, goal.isValid, exercise.holdsLongTermGoal,
              StrengthTrend.goalReachingSet(goal, sessions: history, exercise: exercise.exercise) == nil else { return nil }
        return goal
    }

    /// True for a validated set that reaches the frozen long-term goal: at least its load and reps, and validated at
    /// `completedAt` (the time the session will save) after it was set, like on the detail screen.
    func reachesLongTermGoal(_ set: LiveSet, completedAt: Date?) -> Bool {
        guard let completedAt, let longTermGoal, completedAt >= longTermGoal.setAt else { return false }
        return longTermGoal.isReached(setType: set.setType, weightKg: set.weightKg, reps: set.reps)
    }
}

extension LiveSession {
    /// The sets that reach their exercise's long-term goal for the first time: at most one per exercise, the first in session
    /// order, as the detail screen finds it once the session is saved. A session entered after the fact is read at the times
    /// it will save, spread over its duration.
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
