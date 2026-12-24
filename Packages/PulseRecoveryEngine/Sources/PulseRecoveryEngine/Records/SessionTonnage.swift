import PulseDomain

/// Tonnage of a session: sum of `charge × répétitions` of the non-warmup sets (spec M4 §8.2).
public enum SessionTonnage {
    /// External load: the entered load. Bodyweight: the added weight, if any. Assisted: zero.
    public static func kilograms(of sets: [WorkoutSet], loadKind: (ExerciseReference) -> LoadKind) -> Double {
        sets.reduce(0) { total, set in
            guard set.setType != .warmup, let reps = set.actualReps else { return total }
            switch loadKind(set.exercise) {
            case .external, .bodyweight: return total + (set.actualWeightKg ?? 0) * Double(reps)
            case .assisted: return total
            }
        }
    }
}
