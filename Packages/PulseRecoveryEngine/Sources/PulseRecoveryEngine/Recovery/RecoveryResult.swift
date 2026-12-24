import Foundation
import PulseDomain

/// A factor's contribution to the day's score. `weight` is the weight after renormalization over the present factors.
public struct FactorScore: Sendable, Equatable {
    public let factor: Factor
    public let score: Double
    public let weight: Double
    public let todayValue: Double
    public let baselineValue: Double?

    public init(factor: Factor, score: Double, weight: Double, todayValue: Double, baselineValue: Double?) {
        self.factor = factor
        self.score = score
        self.weight = weight
        self.todayValue = todayValue
        self.baselineValue = baselineValue
    }
}

/// A day's recovery score, with its breakdown by factor.
public struct RecoveryResult: Sendable, Equatable {
    public let day: Date
    public let score: Double
    public let category: RecoveryCategory
    /// Present factors, always in the order `hrv`, `restingHeartRate`, `sleep`.
    public let factors: [FactorScore]
    /// Missing factors, in the same order.
    public let missing: [Factor]
    public let calibration: CalibrationState
    /// What the calculation says about itself for the « Pourquoi » screen.
    public let insight: RecoveryInsight?
    /// The morning feeling and what it changes in the measured score; `nil` without a check-in. `score` is then `feeling.score`.
    public let feeling: FeelingAdjustment.Result?

    public init(day: Date, score: Double, category: RecoveryCategory, factors: [FactorScore], missing: [Factor],
                calibration: CalibrationState, insight: RecoveryInsight? = nil, feeling: FeelingAdjustment.Result? = nil) {
        self.day = day
        self.score = score
        self.category = category
        self.factors = factors
        self.missing = missing
        self.calibration = calibration
        self.insight = insight
        self.feeling = feeling
    }

    /// True with a complete baseline and all factors present (spec V1 §6.3). No longer the rule for raising loads:
    /// `ProgressionPolicy.make` decides it from the day's category, calibration in progress or missing factor included (issue #201).
    /// Kept for the engine scenarios, which still read it.
    public var allowsProgressiveOverload: Bool {
        calibration == .ready && missing.isEmpty
    }
}

/// Result of the calculation: a measured score, or a check-in to ask for when too many factors are missing.
public enum RecoveryOutcome: Sendable, Equatable {
    case measured(RecoveryResult)
    case needsCheckIn(missing: [Factor])
}
