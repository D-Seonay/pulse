import Foundation

/// L'écart entre la tendance du poids et le poids visé. Il se dit dans les deux sens : un objectif dépassé redevient un écart
/// à reprendre, sans supposer qu'on voulait maigrir ou grossir.
public struct WeightGoal: Sendable, Equatable {
    /// Sous cet écart, en kilos, l'objectif est atteint : la tendance bouge encore de quelques centaines de grammes.
    public static let reachedToleranceKg = 0.5

    public let targetKg: Double
    public let currentKg: Double

    /// Nul sans objectif ou sans tendance.
    public init?(targetKg: Double?, currentKg: Double?) {
        guard let targetKg, let currentKg, targetKg.isFinite, currentKg.isFinite else { return nil }
        self.targetKg = targetKg
        self.currentKg = currentKg
    }

    /// Les kilos qui restent, toujours positifs ; `direction` dit s'il faut les perdre ou les prendre.
    public var remainingKg: Double { abs(targetKg - currentKg) }

    public var isReached: Bool { remainingKg < Self.reachedToleranceKg }

    public enum Direction: Sendable, Equatable {
        case lose
        case gain
    }

    /// Perdre si la tendance est au-dessus de l'objectif, prendre sinon.
    public var direction: Direction { currentKg > targetKg ? .lose : .gain }
}
