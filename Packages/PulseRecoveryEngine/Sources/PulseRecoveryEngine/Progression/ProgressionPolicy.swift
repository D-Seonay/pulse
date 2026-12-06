import PulseDomain

/// Ce que le jour permet pour les charges (spec M4 §8.1, tableau « Politique du jour »).
public struct ProgressionPolicy: Sendable, Equatable, Codable {
    public var allowsIncrease: Bool

    public init(allowsIncrease: Bool) {
        self.allowsIncrease = allowsIncrease
    }

    /// La réponse « Courbatures et douleurs » du check-in (0 « Douleur aiguë », 1 « Marquées ») jusqu'à laquelle un score
    /// estimé ne monte rien.
    public static let blockingCheckInPain = 1

    /// La hausse est permise sans adaptation, sans score, ou avec un score optimal ou normal. La catégorie du jour décide :
    /// ni un facteur manquant, ni une calibration en cours ne la bloquent (issue #201 : une montre portée trois nuits par
    /// semaine ne finit jamais la calibration). La fatigue et le surmenage la bloquent, mesurés ou estimés (« Séance
    /// d'origine » après un surmenage comprise). Un score estimé vient du seul check-in, où la douleur ne pèse que 35 % :
    /// « Douleur aiguë » ou « Marquées » peut laisser un score normal, et bloque donc la hausse à part. `checkInPain` est
    /// cette réponse ; inconnue, un score estimé ne monte rien.
    public static func make(recovery: DailyRecovery?, adaptationEnabled: Bool, startsOriginalAfterOverreach: Bool,
                            checkInPain: Int? = nil) -> ProgressionPolicy {
        guard adaptationEnabled, let recovery else { return ProgressionPolicy(allowsIncrease: true) }
        guard !startsOriginalAfterOverreach else { return ProgressionPolicy(allowsIncrease: false) }
        if recovery.isEstimated, (checkInPain ?? 0) <= blockingCheckInPain { return ProgressionPolicy(allowsIncrease: false) }
        switch recovery.category {
        case .optimal, .normal: return ProgressionPolicy(allowsIncrease: true)
        case .moderateFatigue, .overreached: return ProgressionPolicy(allowsIncrease: false)
        }
    }
}
