import Foundation

/// The gap between the weight trend and the target weight. It is stated both ways: a goal that was passed becomes a gap to
/// recover again, without assuming the user wanted to lose or gain.
public struct WeightGoal: Sendable, Equatable {
    /// Under this gap, in kilos, the goal is reached: the trend still moves by a few hundred grams.
    public static let reachedToleranceKg = 0.5

    public let targetKg: Double
    public let currentKg: Double

    /// Nil without a goal or without a trend.
    public init?(targetKg: Double?, currentKg: Double?) {
        guard let targetKg, let currentKg, targetKg.isFinite, currentKg.isFinite else { return nil }
        self.targetKg = targetKg
        self.currentKg = currentKg
    }

    /// The kilos that remain, always positive; `direction` says whether to lose or gain them.
    public var remainingKg: Double { abs(targetKg - currentKg) }

    public var isReached: Bool { remainingKg < Self.reachedToleranceKg }

    public enum Direction: Sendable, Equatable {
        case lose
        case gain
    }

    /// Lose if the trend is above the goal, gain otherwise.
    public var direction: Direction { currentKg > targetKg ? .lose : .gain }
}
