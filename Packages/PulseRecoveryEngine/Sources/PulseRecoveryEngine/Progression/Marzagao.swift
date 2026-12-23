import Foundation

/// The load ↔ reps equivalence of Marzagao (2026, preprint arXiv:2603.17495), taken from Overload (`SPEC.md` §7.10):
/// M(w, r) = w × (1 + (r − 1)^0.85 / k(w)), with k(w) = max(0.5; −2.55 + 4.58 × ln w), w in kilos.
///
/// It was fitted so that two sets of the same person (80 kg × 8 and 90 kg × 5) give the same result, and it
/// accounts for a fact Brzycki or Epley ignore: on a light load, each rep weighs more. It is used
/// **only to compare two sets with each other** (how many reps after a load increase): it has not been validated on
/// real 1RMs, and the displayed 1RM stays Brzycki's (`OneRepMax`).
public enum Marzagao {
    /// Beyond 30 reps, we leave the domain the formula was fitted on.
    public static let maximumReps = 30
    private static let exponent = 0.85

    /// The load coefficient: never below 0.5, so very small loads stay in the domain.
    static func coefficient(_ weightKg: Double) -> Double {
        max(0.5, -2.55 + 4.58 * log(weightKg))
    }

    /// The max load equivalent to `weightKg` × `reps`.
    static func equivalentMax(weightKg: Double, reps: Int) -> Double {
        weightKg * (1 + pow(Double(reps - 1), exponent) / coefficient(weightKg))
    }

    /// The reps at `newWeightKg` equivalent to `weightKg` × `reps`, rounded down: 80 kg × 12 → 10 at 82.5 kg;
    /// 10 kg × 12 → 8 at 12 kg (Epley would give 5). At least 1. `nil` without load, without reps or beyond `maximumReps`.
    public static func equivalentReps(from weightKg: Double, reps: Int, to newWeightKg: Double) -> Int? {
        guard weightKg > 0, newWeightKg > 0, (1...maximumReps).contains(reps) else { return nil }
        let excess = coefficient(newWeightKg) * (equivalentMax(weightKg: weightKg, reps: reps) / newWeightKg - 1)
        guard excess > 0 else { return 1 }
        return Int((1 + pow(excess, 1 / exponent) + 1e-9).rounded(.down))
    }
}
