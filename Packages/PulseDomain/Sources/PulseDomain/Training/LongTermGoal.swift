import Foundation

/// The long-term goal of an exercise (issue #150): a target performance, load × reps, and the date it was set.
public struct LongTermGoal: Sendable, Equatable, Codable {
    public static let repsRange = 1...12

    public var weightKg: Double
    public var reps: Int
    /// When the goal was set: only sets done afterwards can reach it.
    public var setAt: Date

    public init(weightKg: Double, reps: Int, setAt: Date) {
        self.weightKg = weightKg
        self.reps = reps
        self.setAt = setAt
    }

    /// A positive load and 1 to 12 reps, like the estimated 1RM.
    public var isValid: Bool {
        weightKg > 0 && Self.repsRange.contains(reps)
    }

    /// True for a working set (normal or to failure) at or above the target load and reps, like records (« à au moins N reps »).
    /// Warm-ups and drop sets do not count, as in the trend.
    public func isReached(setType: SetType, weightKg: Double?, reps: Int?) -> Bool {
        guard setType == .working || setType == .failure else { return false }
        return (weightKg ?? 0) >= self.weightKg - 1e-9 && (reps ?? 0) >= self.reps
    }
}
