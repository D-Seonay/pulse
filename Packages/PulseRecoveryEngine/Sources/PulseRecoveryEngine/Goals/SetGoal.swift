import Foundation
import PulseDomain

/// The goal of the day for a set: what Pulse proposed when the session started (`plannedWeightKg`, `plannedReps`). A missed
/// goal is deduced from what was entered: there is nothing more to enter.
///
/// Only working sets (normal and to failure) have one: not the warm-up or the drop set. Target reps or a duration are needed.
/// A first time on the exercise has no goal, whatever the load kind (Overload, `SPEC.md` §7.10, « Premier essai »): the
/// session does not freeze one and so records nothing planned. Sessions recorded before still carry the first-time proposal;
/// it is recognized by a missing load for external load and assisted (with a history, Pulse always proposes a load or an
/// assistance, 0 included), not for bodyweight.
public struct SetGoal: Sendable, Equatable {
    /// The target load, added weight or assistance; `nil` means 0 for bodyweight and assisted.
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?

    /// A gap smaller than this is rounding, not a different load.
    static let tolerance = 0.001

    public init?(setType: SetType, weightKg: Double?, reps: Int?, durationSeconds: Int?, loadKind: LoadKind) {
        guard setType == .working || setType == .failure else { return nil }
        let reps = reps.flatMap { $0 > 0 ? $0 : nil }
        let duration = durationSeconds.flatMap { $0 > 0 ? $0 : nil }
        guard reps != nil || duration != nil else { return nil }
        switch loadKind {
        case .external: guard (weightKg ?? 0) > 0 else { return nil }
        case .assisted: guard weightKg != nil else { return nil }
        case .bodyweight: break
        }
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = duration
    }

    /// Reached: a load at least equal (added weight at least equal to bodyweight, assistance at most equal for assisted) **and**
    /// reps or a duration at least equal.
    public func isReached(weightKg actualWeight: Double?, reps actualReps: Int?, durationSeconds actualDuration: Int?,
                          loadKind: LoadKind) -> Bool {
        switch loadKind {
        case .external:
            guard let actualWeight, actualWeight + Self.tolerance >= weightKg ?? 0 else { return false }
        case .bodyweight:
            guard (actualWeight ?? 0) + Self.tolerance >= weightKg ?? 0 else { return false }
        case .assisted:
            guard (actualWeight ?? 0) <= (weightKg ?? 0) + Self.tolerance else { return false }
        }
        if let reps, (actualReps ?? 0) < reps { return false }
        if let durationSeconds, (actualDuration ?? 0) < durationSeconds { return false }
        return true
    }

    /// The goal of a recorded set and whether it was reached; `nil` without a goal. The target duration of a held set is not
    /// recorded: a held set has no goal once the session is over.
    public static func outcome(of set: WorkoutSet, loadKind: LoadKind) -> SetGoalOutcome? {
        guard let goal = SetGoal(setType: set.setType, weightKg: set.plannedWeightKg, reps: set.plannedReps, durationSeconds: nil,
                                 loadKind: loadKind) else { return nil }
        return SetGoalOutcome(goal: goal, isReached: goal.isReached(weightKg: set.actualWeightKg, reps: set.actualReps,
                                                                     durationSeconds: set.durationSeconds, loadKind: loadKind))
    }
}

/// The goal of a recorded set and whether it was reached.
public struct SetGoalOutcome: Sendable, Equatable {
    public var goal: SetGoal
    public var isReached: Bool

    public init(goal: SetGoal, isReached: Bool) {
        self.goal = goal
        self.isReached = isReached
    }
}

/// The exercises that reached their goal out of those that had one: « Objectifs atteints : 4/5 exercices ».
public struct GoalTally: Sendable, Equatable {
    public var reached: Int
    public var total: Int

    public init(reached: Int = 0, total: Int = 0) {
        self.reached = reached
        self.total = total
    }

    /// True with no exercise that has a goal: nothing to show.
    public var isEmpty: Bool { total == 0 }

    /// The share of exercises reached, from 0 to 1; `nil` without a goal.
    public var rate: Double? { total > 0 ? Double(reached) / Double(total) : nil }

    public static func += (lhs: inout GoalTally, rhs: GoalTally) {
        lhs.reached += rhs.reached
        lhs.total += rhs.total
    }
}

/// The count of a session's goals (Overload, `SPEC.md` §7.10).
public enum SessionGoals {
    /// An exercise counts if it has at least one working set with a goal; it is reached if each of these sets is.
    /// Exercises without a goal do not count.
    public static func tally(of sets: [WorkoutSet], loadKind: (ExerciseReference) -> LoadKind) -> GoalTally {
        var order: [ExerciseReference] = []
        var reached: [ExerciseReference: Bool] = [:]
        for set in sets {
            guard let outcome = SetGoal.outcome(of: set, loadKind: loadKind(set.exercise)) else { continue }
            if reached[set.exercise] == nil { order.append(set.exercise) }
            reached[set.exercise] = (reached[set.exercise] ?? true) && outcome.isReached
        }
        return GoalTally(reached: order.filter { reached[$0] == true }.count, total: order.count)
    }
}
