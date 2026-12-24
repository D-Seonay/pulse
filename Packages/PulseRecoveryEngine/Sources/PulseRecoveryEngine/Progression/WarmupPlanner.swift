/// A suggested warmup set: outside volume and outside records.
public struct WarmupSet: Sendable, Equatable {
    public let weightKg: Double
    public let reps: Int

    public init(weightKg: Double, reps: Int) {
        self.weightKg = weightKg
        self.reps = reps
    }
}

/// The automatic warmup (spec M4 §8.3): before the first working set of a compound exercise, the bar alone (on a
/// bar), then 60% and 80% of the first working load, rounded down to what can be loaded.
public enum WarmupPlanner {
    /// The rest after a warmup set.
    public static let restSeconds = 60

    /// The steps: share of the working load and reps. The bar alone does 10 reps, 60% does 5, 80% does
    /// 3 **(builder's choice)**: enough to warm up, too little to tire.
    private static let steps: [(share: Double, reps: Int)] = [(0.6, 5), (0.8, 3)]
    private static let barReps = 10

    /// Does Pulse warm up this exercise? It needs automatic warmup enabled and a main muscle not yet worked in the session;
    /// then a compound exercise, or an exercise setting that asks for one. A setting at 0 turns it off.
    public static func isEligible(autoWarmupEnabled: Bool, isCompound: Bool, warmupSetCount: Int?,
                                  primaryMuscleAlreadyWorked: Bool) -> Bool {
        guard autoWarmupEnabled, !primaryMuscleAlreadyWorked, warmupSetCount != 0 else { return false }
        return isCompound || (warmupSetCount ?? 0) > 0
    }

    /// The warmup sets for a first working set at `firstWorkingKg`. A set that falls back to the bar alone or to an already
    /// planned load disappears, like any set that reaches the working load. `maxCount` keeps the sets closest to the working
    /// load; `nil` keeps them all.
    public static func sets(firstWorkingKg: Double, rounding: WeightRounding, incrementKg: Double, maxCount: Int?) -> [WarmupSet] {
        guard firstWorkingKg > 0 else { return [] }
        var sets: [WarmupSet] = []
        if case .plates(let barKg, _) = rounding, barKg > 0 {
            sets.append(WarmupSet(weightKg: barKg, reps: barReps))
        }
        for step in steps {
            let weight = PlateRounding.floorLoad(firstWorkingKg * step.share, increment: incrementKg, rounding: rounding)
            guard weight > 0, !sets.contains(where: { abs($0.weightKg - weight) < 0.001 }) else { continue }
            sets.append(WarmupSet(weightKg: weight, reps: step.reps))
        }
        sets.removeAll { $0.weightKg >= firstWorkingKg - 0.001 }
        guard let maxCount else { return sets }
        return Array(sets.suffix(max(0, maxCount)))
    }
}
