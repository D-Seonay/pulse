import PulseDomain

/// The load equivalent when an exercise with no history is replaced (spec M4 §8.3): the estimated 1RM of the replaced exercise,
/// converted from one equipment to the other by a coefficient, then brought back to the target reps by inverse Brzycki. It is an
/// approximation, shown as a suggestion to adjust.
public enum EquivalentLoad {
    /// The strength an equipment lets you express, relative to the barbell **(builder's choice, approximation)**. Dumbbells
    /// and the kettlebell count the load of one hand, as they are logged; the guided machine and the Smith machine help a bit;
    /// the cable loses to its pulleys. Resistance band and bodyweight have no comparable load.
    private static func strength(_ equipment: Equipment) -> Double? {
        switch equipment {
        case .barbell: 1
        case .smithMachine: 1.05
        case .ezBar: 0.9
        case .machine: 1.1
        case .cable: 0.7
        case .dumbbell: 0.4
        case .kettlebell: 0.35
        case .band, .bodyweight, .medicineBall: nil
        }
    }

    /// The coefficient from `from` to `to`; `nil` when either has no comparable load. Going there and back gives 1.
    public static func coefficient(from: Equipment, to: Equipment) -> Double? {
        guard let source = strength(from), let target = strength(to) else { return nil }
        return target / source
    }

    /// The load suggested on the replacement exercise for `targetReps` reps, when switching from equipment `switching.from` to
    /// equipment `switching.to`, rounded to what can be loaded (never less than the bar), or `nil` without 1RM, without reps
    /// or between incomparable equipment. Beyond 20 reps, the estimate stops at 20: Brzycki is not worth much beyond that.
    public static func estimate(oneRepMaxKg: Double, switching: (from: Equipment, to: Equipment), targetReps: Int,
                                rounding: WeightRounding, incrementKg: Double) -> Double? {
        guard oneRepMaxKg > 0, targetReps > 0,
              let coefficient = coefficient(from: switching.from, to: switching.to) else { return nil }
        let reps = Double(min(targetReps, 20))
        let raw = oneRepMaxKg * coefficient * (37 - reps) / 36
        let load = PlateRounding.nearestLoad(raw, increment: incrementKg, rounding: rounding)
        if case .plates(let barKg, _) = rounding { return max(load, barKg) }
        return load > 0 ? load : nil
    }
}
