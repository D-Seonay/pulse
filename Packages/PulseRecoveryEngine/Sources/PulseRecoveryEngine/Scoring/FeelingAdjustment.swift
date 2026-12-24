import PulseDomain

/// How the user feels in the morning when the score is measured: a slight modifier, the measured score stays the core.
///
/// - The modifier is one tenth of the gap between the check-in score and the measured score, capped at ± `cap` points and
///   counted in whole points: the score stays an integer (`RecoveryScore`), the one displayed.
/// - It can lower the category (feeling bad makes the session more cautious), never raise it: a feeling better than the
///   measurement raises the score at most up to the highest score of its category (64 for moderate fatigue). A red day
///   therefore never turns green.
public enum FeelingAdjustment {
    /// The modifier's cap, in points.
    public static let cap = 5.0
    /// The share of the felt / measured gap that goes into the score.
    static let share = 0.1

    /// The measured score and what the feeling changes in it.
    public struct Result: Sendable, Equatable {
        /// The measured score, before the feeling.
        public var measured: Double
        /// The points added (or removed) by the feeling, capped and bounded to the measured category.
        public var points: Double
        public var score: Double { measured + points }
    }

    /// `measured` is the measured score, already rounded; a score read with its decimals (saved before #202) is first brought back
    /// to the displayed integer, so that the starting category is the one the screen showed.
    public static func apply(measured: Double, checkInScore: Double) -> Result {
        let measured = RecoveryScore.rounded(measured)
        let raw = min(cap, max(-cap, (checkInScore - measured) * share))
        var adjusted = RecoveryScore.rounded(measured + raw)
        if adjusted > measured, let ceiling = RecoveryCategory(score: measured).ceiling, adjusted > ceiling {
            adjusted = max(measured, ceiling)
        }
        return Result(measured: measured, points: adjusted - measured)
    }
}

extension RecoveryCategory {
    /// The highest whole score of the category (64 for moderate fatigue); `nil` for optimal, which goes up to 100.
    var ceiling: Double? {
        switch self {
        case .overreached: 39
        case .moderateFatigue: 64
        case .normal: 89
        case .optimal: nil
        }
    }
}
