import PulseDomain

/// Ce que le jour permet pour les charges (spec M4 §8.1, tableau « Politique du jour »).
public struct ProgressionPolicy: Sendable, Equatable, Codable {
    public var allowsIncrease: Bool

    public init(allowsIncrease: Bool) {
        self.allowsIncrease = allowsIncrease
    }

    /// La réponse « Courbatures et douleurs » du check-in (0 « Douleur aiguë », 1 « Marquées ») jusqu'à laquelle rien ne monte,
    /// score mesuré ou estimé (#273).
    public static let blockingCheckInPain = 1

    /// La hausse est permise sans adaptation, sans score, ou avec un score optimal ou normal. La catégorie du jour décide :
    /// ni un facteur manquant, ni une calibration en cours ne la bloquent (issue #201 : une montre portée trois nuits par
    /// semaine ne finit jamais la calibration). La fatigue et le surmenage la bloquent, mesurés ou estimés (« Séance
    /// d'origine » après un surmenage comprise).
    ///
    /// La douleur du check-in (`checkInPain`) bloque la hausse à part, quelle que soit la catégorie : dans un score estimé elle
    /// ne pèse que 35 %, et un jour mesuré le check-in ne pousse le score que de ± 5 points (`FeelingAdjustment`). « Douleur
    /// aiguë » ou « Marquées » peut donc laisser un score normal, avec ou sans montre ; ces deux réponses bloquent la hausse
    /// (#273, **choix du constructeur, à confirmer**). Sans réponse, un score estimé ne monte rien (la douleur n'est pas
    /// connue), un score mesuré suit sa catégorie.
    public static func make(recovery: DailyRecovery?, adaptationEnabled: Bool, startsOriginalAfterOverreach: Bool,
                            checkInPain: Int? = nil) -> ProgressionPolicy {
        guard adaptationEnabled, let recovery else { return ProgressionPolicy(allowsIncrease: true) }
        guard !startsOriginalAfterOverreach else { return ProgressionPolicy(allowsIncrease: false) }
        let pain = checkInPain ?? (recovery.isEstimated ? 0 : Int.max)
        if pain <= blockingCheckInPain { return ProgressionPolicy(allowsIncrease: false) }
        switch recovery.category {
        case .optimal, .normal: return ProgressionPolicy(allowsIncrease: true)
        case .moderateFatigue, .overreached: return ProgressionPolicy(allowsIncrease: false)
        }
    }
}
