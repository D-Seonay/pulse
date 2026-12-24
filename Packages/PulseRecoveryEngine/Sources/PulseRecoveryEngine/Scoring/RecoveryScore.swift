/// The recovery score is a whole number from 0 to 100 (#202).
///
/// It is rounded once, in the engine, before the category is computed: the screen showed « 65 » for a score of 64.6 filed as
/// moderate fatigue (lighter session), and « 90 » for an 89.5 filed as normal. The measured score
/// (`RecoveryCalculator.weightedScore`), the estimated check-in score (`CheckInScorer`) and the feeling (`FeelingAdjustment`)
/// all go through here; nothing downstream sees decimals anymore. The factor sub-scores keep theirs.
public enum RecoveryScore {
    /// Rounding to nearest, half up (64.5 gives 65, as displayed), bounded to 0…100.
    public static func rounded(_ raw: Double) -> Double {
        min(100, max(0, raw.rounded()))
    }
}
