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

    /// La réponse jusqu'à laquelle un score mesuré ne monte rien : « Douleur aiguë » seulement (#273). « Marquées » peut être de
    /// fortes courbatures aux jambes, qui ne doivent pas bloquer le haut du corps ; la montre a déjà mesuré la récupération.
    public static let blockingMeasuredCheckInPain = 0

    /// La réponse du check-in qui bloque la hausse pour ce score : `blockingCheckInPain` estimé, `blockingMeasuredCheckInPain`
    /// mesuré.
    public static func blockingPain(isEstimated: Bool) -> Int {
        isEstimated ? blockingCheckInPain : blockingMeasuredCheckInPain
    }

    /// Vrai quand la réponse douleur du check-in (`checkInPain`) bloque à elle seule la hausse d'un score `recovery` : « Douleur
    /// aiguë » ou « Marquées » pour un score estimé, « Douleur aiguë » pour un score mesuré. Sans réponse, un score estimé ne
    /// monte rien (la douleur n'est pas connue), un score mesuré suit sa catégorie.
    public static func checkInPainBlocks(_ checkInPain: Int?, recovery: DailyRecovery) -> Bool {
        guard let checkInPain else { return recovery.isEstimated }
        return checkInPain <= blockingPain(isEstimated: recovery.isEstimated)
    }

    /// La hausse est permise sans adaptation, sans score, ou avec un score optimal ou normal. La catégorie du jour décide :
    /// ni un facteur manquant, ni une calibration en cours ne la bloquent (issue #201 : une montre portée trois nuits par
    /// semaine ne finit jamais la calibration). La fatigue et le surmenage la bloquent, mesurés ou estimés (« Séance
    /// d'origine » après un surmenage comprise).
    ///
    /// La douleur du check-in (`checkInPain`) bloque la hausse à part, quelle que soit la catégorie (`checkInPainBlocks`) :
    /// dans un score estimé elle ne pèse que 35 %, et « Douleur aiguë » ou « Marquées » peut laisser un score normal ; un jour
    /// mesuré, le check-in ne pousse le score que de ± 5 points (`FeelingAdjustment`), et « Douleur aiguë » seule bloque la
    /// hausse (#273, **choix du constructeur, à confirmer**).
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
