import Foundation
import PulseDomain

/// The summary of a strength training day: work sets, estimated duration, maximum intensity and muscles worked. A mixed day
/// is summarized from its circuit instead: its steps, its estimated duration and its run distance.
public struct SessionSummary: Sendable, Equatable {
    public var setCount: Int
    public var estimatedMinutes: Int
    public var maxRPE: Double
    public var topMuscles: [Muscle]
    public var muscleWeights: [Muscle: Double]
    /// The steps of a mixed day, all rounds; `nil` for any other day.
    public var mixedStepCount: Int?
    /// The run distance of a mixed day (m); 0 for any other day.
    public var runMeters: Double

    public init(setCount: Int, estimatedMinutes: Int, maxRPE: Double, topMuscles: [Muscle], muscleWeights: [Muscle: Double],
                mixedStepCount: Int? = nil, runMeters: Double = 0) {
        self.setCount = setCount
        self.estimatedMinutes = estimatedMinutes
        self.maxRPE = maxRPE
        self.topMuscles = topMuscles
        self.muscleWeights = muscleWeights
        self.mixedStepCount = mixedStepCount
        self.runMeters = runMeters
    }

    private static let effortSeconds = 45
    private static let topMuscleCount = 3

    public static func make(day: RoutineDay, directory: ExerciseDirectory) -> SessionSummary {
        if let circuit = day.mixedCircuit {
            // Never from the fallback stations, which only an older app version reads: no sets, no RPE, no muscle map.
            return SessionSummary(setCount: 0, estimatedMinutes: circuit.estimatedMinutes, maxRPE: 0, topMuscles: [],
                                  muscleWeights: [:], mixedStepCount: circuit.sequence.count, runMeters: circuit.runMeters)
        }
        let exercises = day.exercises.sorted { $0.order < $1.order }
        let weights = muscleWeights(of: exercises, directory: directory)
        return SessionSummary(
            setCount: exercises.reduce(0) { $0 + $1.sets },
            estimatedMinutes: estimatedMinutes(of: exercises),
            maxRPE: exercises.map(\.targetRPE).max() ?? 0,
            topMuscles: topMuscles(of: weights),
            muscleWeights: weights
        )
    }

    /// 1 per set for a primary muscle, 0.5 for a secondary one; a reference unknown to the directory is ignored.
    private static func muscleWeights(of exercises: [RoutineExercise], directory: ExerciseDirectory) -> [Muscle: Double] {
        var weights: [Muscle: Double] = [:]
        for routineExercise in exercises {
            guard let exercise = directory.info(routineExercise.exercise) else { continue }
            let sets = Double(routineExercise.sets)
            for muscle in exercise.primaryMuscles { weights[muscle, default: 0] += sets }
            for muscle in exercise.secondaryMuscles where !exercise.primaryMuscles.contains(muscle) {
                weights[muscle, default: 0] += sets / 2
            }
        }
        return weights
    }

    /// The three most worked muscles; at equal weight, the order of `Muscle.allCases`.
    private static func topMuscles(of weights: [Muscle: Double]) -> [Muscle] {
        let order = Dictionary(uniqueKeysWithValues: Muscle.allCases.enumerated().map { ($1, $0) })
        let ranked = weights.keys.sorted { lhs, rhs in
            let (left, right) = (weights[lhs] ?? 0, weights[rhs] ?? 0)
            return left == right ? (order[lhs] ?? 0) < (order[rhs] ?? 0) : left > right
        }
        return Array(ranked.prefix(topMuscleCount))
    }

    /// 45 s of effort per set; a rest after each set except the last of the session. A superset counts per round: 2 × 45 s of
    /// effort and a single rest, the longer of the two. Rounded to the nearest 5 minutes.
    private static func estimatedMinutes(of exercises: [RoutineExercise]) -> Int {
        var rounds: [(effort: Int, rest: Int)] = []
        var handledGroups: Set<Int> = []
        for exercise in exercises {
            guard let group = exercise.supersetGroup else {
                rounds += Array(repeating: (effortSeconds, exercise.restSeconds), count: exercise.sets)
                continue
            }
            guard handledGroups.insert(group).inserted else { continue }
            let members = exercises.filter { $0.supersetGroup == group }
            for round in 0..<(members.map(\.sets).max() ?? 0) {
                let active = members.filter { $0.sets > round }
                rounds.append((effortSeconds * active.count, active.map(\.restSeconds).max() ?? 0))
            }
        }
        guard !rounds.isEmpty else { return 0 }
        let seconds = rounds.reduce(0) { $0 + $1.effort + $1.rest } - (rounds.last?.rest ?? 0)
        return Int((Double(seconds) / 300).rounded()) * 5
    }
}
