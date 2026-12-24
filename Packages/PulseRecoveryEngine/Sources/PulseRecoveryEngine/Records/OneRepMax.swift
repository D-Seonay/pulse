/// Estimate of the one-rep max by the Brzycki formula (spec M4 §8.2).
public enum OneRepMax {
    public static let maxReps = 12

    /// `charge × 36 / (37 − répétitions)` for 1 to 12 reps and a positive load, otherwise `nil`.
    public static func brzycki(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, (1...maxReps).contains(reps) else { return nil }
        return weightKg * 36 / Double(37 - reps)
    }
}
