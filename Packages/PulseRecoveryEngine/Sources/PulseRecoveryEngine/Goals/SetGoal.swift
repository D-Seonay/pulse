import Foundation
import PulseDomain

/// L'objectif du jour d'une série : ce que Pulse a proposé au lancement de la séance (`plannedWeightKg`, `plannedReps`). Un
/// objectif manqué se déduit de ce qui a été saisi : il n'y a rien à saisir en plus.
///
/// Seules les séries de travail (normales et à l'échec) en ont un : ni l'échauffement ni la série dégressive. Il faut des
/// répétitions ou une durée visées. Un premier passage sur l'exercice n'a pas d'objectif, quel que soit le genre de charge
/// (Overload, `SPEC.md` §7.10, « Premier essai ») : la séance n'en fige pas et n'enregistre donc rien de prévu. Les séances
/// enregistrées avant portent encore la proposition du premier passage ; elle se reconnaît à une charge absente en charge
/// externe et en assisté (avec un historique, Pulse propose toujours une charge ou une assistance, 0 compris), pas au poids
/// du corps.
public struct SetGoal: Sendable, Equatable {
    /// La charge, le lest ou l'assistance visés ; `nil` vaut 0 au poids du corps et en assisté.
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?

    /// Un écart plus petit que celui-ci est un arrondi, pas une charge différente.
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

    /// Atteint : une charge au moins égale (un lest au moins égal au poids du corps, une assistance au plus égale en assisté)
    /// **et** des répétitions ou une durée au moins égales.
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

    /// L'objectif d'une série enregistrée et s'il a été atteint ; `nil` sans objectif. La durée visée d'une série tenue n'est
    /// pas enregistrée : une série tenue n'a pas d'objectif une fois la séance finie.
    public static func outcome(of set: WorkoutSet, loadKind: LoadKind) -> SetGoalOutcome? {
        guard let goal = SetGoal(setType: set.setType, weightKg: set.plannedWeightKg, reps: set.plannedReps, durationSeconds: nil,
                                 loadKind: loadKind) else { return nil }
        return SetGoalOutcome(goal: goal, isReached: goal.isReached(weightKg: set.actualWeightKg, reps: set.actualReps,
                                                                     durationSeconds: set.durationSeconds, loadKind: loadKind))
    }
}

/// L'objectif d'une série enregistrée et s'il a été atteint.
public struct SetGoalOutcome: Sendable, Equatable {
    public var goal: SetGoal
    public var isReached: Bool

    public init(goal: SetGoal, isReached: Bool) {
        self.goal = goal
        self.isReached = isReached
    }
}

/// Les exercices qui ont atteint leur objectif sur ceux qui en avaient un : « Objectifs atteints : 4/5 exercices ».
public struct GoalTally: Sendable, Equatable {
    public var reached: Int
    public var total: Int

    public init(reached: Int = 0, total: Int = 0) {
        self.reached = reached
        self.total = total
    }

    /// Vrai sans exercice qui ait un objectif : rien à afficher.
    public var isEmpty: Bool { total == 0 }

    /// La part des exercices atteints, de 0 à 1 ; `nil` sans objectif.
    public var rate: Double? { total > 0 ? Double(reached) / Double(total) : nil }

    public static func += (lhs: inout GoalTally, rhs: GoalTally) {
        lhs.reached += rhs.reached
        lhs.total += rhs.total
    }
}

/// Le compte des objectifs d'une séance (Overload, `SPEC.md` §7.10).
public enum SessionGoals {
    /// Un exercice compte s'il a au moins une série de travail avec un objectif ; il est atteint si chacune de ces séries l'est.
    /// Les exercices sans objectif ne comptent pas.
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
