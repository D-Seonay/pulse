import PulseDomain

/// Ce que le jour permet pour les charges (spec M4 §8.1, tableau « Politique du jour »).
public struct ProgressionPolicy: Sendable, Equatable, Codable {
    public var allowsIncrease: Bool

    public init(allowsIncrease: Bool) {
        self.allowsIncrease = allowsIncrease
    }

    /// La hausse est permise sans adaptation, sans score, ou avec un score optimal ou normal. La catégorie du jour décide
    /// seule : ni un facteur manquant, ni une calibration en cours, ni un score estimé par le check-in ne la bloquent
    /// (issue #201 : une montre portée trois nuits par semaine ne finit jamais la calibration). La fatigue et le surmenage la
    /// bloquent, mesurés ou estimés (« Séance d'origine » après un surmenage comprise).
    public static func make(recovery: DailyRecovery?, adaptationEnabled: Bool, startsOriginalAfterOverreach: Bool) -> ProgressionPolicy {
        guard adaptationEnabled, let recovery else { return ProgressionPolicy(allowsIncrease: true) }
        guard !startsOriginalAfterOverreach else { return ProgressionPolicy(allowsIncrease: false) }
        switch recovery.category {
        case .optimal, .normal: return ProgressionPolicy(allowsIncrease: true)
        case .moderateFatigue, .overreached: return ProgressionPolicy(allowsIncrease: false)
        }
    }
}
