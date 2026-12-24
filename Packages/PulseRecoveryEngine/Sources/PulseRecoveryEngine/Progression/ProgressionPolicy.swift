import PulseDomain

/// What the day allows for loads (spec M4 §8.1, table « Politique du jour »).
public struct ProgressionPolicy: Sendable, Equatable, Codable {
    public var allowsIncrease: Bool

    public init(allowsIncrease: Bool) {
        self.allowsIncrease = allowsIncrease
    }

    /// The « Courbatures et douleurs » check-in answer (0 « Douleur aiguë », 1 « Marquées ») up to which an estimated score
    /// raises nothing.
    public static let blockingCheckInPain = 1

    /// The answer up to which a measured score raises nothing: « Douleur aiguë » only (#273). « Marquées » can be heavy
    /// leg soreness, which should not block the upper body; the watch has already measured recovery.
    public static let blockingMeasuredCheckInPain = 0

    /// The check-in answer that blocks the increase for this score: `blockingCheckInPain` estimated, `blockingMeasuredCheckInPain`
    /// measured.
    public static func blockingPain(isEstimated: Bool) -> Int {
        isEstimated ? blockingCheckInPain : blockingMeasuredCheckInPain
    }

    /// True when the check-in pain answer (`checkInPain`) alone blocks the increase for a `recovery` score: « Douleur
    /// aiguë » or « Marquées » for an estimated score, « Douleur aiguë » for a measured score. Without an answer, an estimated score
    /// raises nothing (pain is not known), a measured score follows its category.
    public static func checkInPainBlocks(_ checkInPain: Int?, recovery: DailyRecovery) -> Bool {
        guard let checkInPain else { return recovery.isEstimated }
        return checkInPain <= blockingPain(isEstimated: recovery.isEstimated)
    }

    /// The increase is allowed without adaptation, without a score, or with an optimal or normal score. The day's category decides:
    /// neither a missing factor nor a calibration in progress blocks it (issue #201: a watch worn three nights a
    /// week never finishes calibration). Fatigue and overreach block it, measured or estimated (« Séance
    /// d'origine » after an overreach included).
    ///
    /// Check-in pain (`checkInPain`) blocks the increase separately, whatever the category (`checkInPainBlocks`):
    /// in an estimated score it weighs only 35 %, and « Douleur aiguë » or « Marquées » can leave a normal score; on a
    /// measured day, the check-in only moves the score by ± 5 points (`FeelingAdjustment`), and « Douleur aiguë » alone blocks the
    /// increase (#273, **builder's choice, to be confirmed**).
    public static func make(recovery: DailyRecovery?, adaptationEnabled: Bool, startsOriginalAfterOverreach: Bool,
                            checkInPain: Int? = nil) -> ProgressionPolicy {
        guard adaptationEnabled, let recovery else { return ProgressionPolicy(allowsIncrease: true) }
        guard !startsOriginalAfterOverreach else { return ProgressionPolicy(allowsIncrease: false) }
        if checkInPainBlocks(checkInPain, recovery: recovery) { return ProgressionPolicy(allowsIncrease: false) }
        switch recovery.category {
        case .optimal, .normal: return ProgressionPolicy(allowsIncrease: true)
        case .moderateFatigue, .overreached: return ProgressionPolicy(allowsIncrease: false)
        }
    }
}
