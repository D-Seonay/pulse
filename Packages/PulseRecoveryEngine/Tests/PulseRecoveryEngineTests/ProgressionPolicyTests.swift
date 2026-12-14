import PulseDomain
@testable import PulseRecoveryEngine
import Testing

struct ProgressionPolicyTests {
    private func allowsIncrease(_ recovery: DailyRecovery?, adaptation: Bool = true, original: Bool = false,
                                pain: Int? = nil) -> Bool {
        ProgressionPolicy.make(recovery: recovery, adaptationEnabled: adaptation, startsOriginalAfterOverreach: original,
                               checkInPain: pain).allowsIncrease
    }

    @Test func policyFollowsTheDayTable() {
        #expect(ProgressionPolicy.make(recovery: nil, adaptationEnabled: true, startsOriginalAfterOverreach: false).allowsIncrease)
        #expect(ProgressionPolicy.make(recovery: .measured(score: 72), adaptationEnabled: true,
                                       startsOriginalAfterOverreach: false).allowsIncrease)
        #expect(ProgressionPolicy.make(recovery: .measured(score: 72, missing: [.hrv]), adaptationEnabled: true,
                                       startsOriginalAfterOverreach: false).allowsIncrease)
        #expect(!ProgressionPolicy.make(recovery: .measured(score: 55), adaptationEnabled: true,
                                        startsOriginalAfterOverreach: false).allowsIncrease)
        #expect(ProgressionPolicy.make(recovery: .estimated(score: 92), adaptationEnabled: true,
                                       startsOriginalAfterOverreach: false, checkInPain: 4).allowsIncrease)
        #expect(ProgressionPolicy.make(recovery: .measured(score: 92, calibrating: 8), adaptationEnabled: true,
                                       startsOriginalAfterOverreach: false).allowsIncrease)
        #expect(!ProgressionPolicy.make(recovery: .measured(score: 30), adaptationEnabled: true,
                                        startsOriginalAfterOverreach: true).allowsIncrease)
        #expect(ProgressionPolicy.make(recovery: .measured(score: 55), adaptationEnabled: false,
                                       startsOriginalAfterOverreach: false).allowsIncrease)
    }

    @Test func optimalAndNormalScoresAllowTheIncrease() {
        #expect(allowsIncrease(.measured(score: 95)))
        #expect(allowsIncrease(.measured(score: 65)))
        #expect(allowsIncrease(.measured(score: 89, missing: [.hrv, .sleep, .restingHeartRate])))
    }

    @Test func overreachBlocksTheIncreaseWithOrWithoutTheOriginalSession() {
        #expect(!allowsIncrease(.measured(score: 30)))
        #expect(!allowsIncrease(.measured(score: 30), original: true))
        #expect(!allowsIncrease(.measured(score: 80), original: true))
    }

    /// Une calibration en cours ne bloque plus la hausse (issue #201) : une montre portée trois nuits par semaine ne la finit
    /// jamais. Elle compte comme un facteur manquant : la catégorie du jour décide.
    @Test func calibrationFollowsTheCategoryLikeAMissingFactor() {
        #expect(allowsIncrease(.measured(score: 95, calibrating: 1)))
        #expect(allowsIncrease(.measured(score: 65, calibrating: 13)))
        #expect(allowsIncrease(.measured(score: 72, missing: [.hrv], calibrating: 0)))
        #expect(!allowsIncrease(.measured(score: 55, calibrating: 8)))
        #expect(!allowsIncrease(.measured(score: 30, calibrating: 8)))
        #expect(!allowsIncrease(.measured(score: 80, calibrating: 8), original: true))
    }

    /// Un score estimé par le check-in suit sa catégorie, lui aussi : un ressenti défavorable bloque, un bon ressenti non.
    @Test func anEstimatedScoreFollowsItsCategory() {
        #expect(allowsIncrease(.estimated(score: 92), pain: 4))
        #expect(allowsIncrease(.estimated(score: 65), pain: 2))
        #expect(!allowsIncrease(.estimated(score: 55), pain: 4))
        #expect(!allowsIncrease(.estimated(score: 30), pain: 4))
    }

    /// Le check-in pondère la douleur à 35 % : sommeil et motivation au mieux, « Douleur aiguë » donne 65 et « Marquées » 74,
    /// deux scores normaux. Une douleur aiguë ou marquée bloque donc la hausse d'un score estimé ; « Modérées » la laisse.
    @Test func aMarkedPainBlocksTheIncreaseOfAnEstimatedScore() {
        let acute = CheckInScorer.score(CheckInAnswers(sleep: 4, pain: 0, motivation: 4))
        let marked = CheckInScorer.score(CheckInAnswers(sleep: 4, pain: 1, motivation: 4))
        #expect(acute == 65 && marked == 74)
        #expect(!allowsIncrease(.estimated(score: acute), pain: 0))
        #expect(!allowsIncrease(.estimated(score: marked), pain: 1))
        #expect(allowsIncrease(.estimated(score: 83), pain: 2))
        // Sans la réponse, un score estimé ne monte rien : la douleur n'est pas connue.
        #expect(!allowsIncrease(.estimated(score: 92)))
        // Adaptation coupée : rien ne bloque.
        #expect(allowsIncrease(.estimated(score: 65), adaptation: false, pain: 0))
    }

    /// Un jour mesuré, le check-in ne pousse le score que de ± 5 points : une douleur aiguë laisse un 80 normal. « Douleur
    /// aiguë » bloque donc la hausse d'un score mesuré (#273) ; « Marquées » non (de fortes courbatures aux jambes ne doivent
    /// pas bloquer le haut du corps), ni « Modérées » et au-delà.
    @Test func anAcutePainBlocksTheIncreaseOfAMeasuredScore() {
        #expect(!allowsIncrease(.measured(score: 80), pain: 0))
        #expect(!allowsIncrease(.measured(score: 95), pain: 0))
        #expect(allowsIncrease(.measured(score: 95), pain: 1))
        #expect(allowsIncrease(.measured(score: 80), pain: 2))
        #expect(allowsIncrease(.measured(score: 80), pain: 4))
        // Sans check-in, un score mesuré suit sa catégorie : la mesure suffit.
        #expect(allowsIncrease(.measured(score: 80)))
        // Adaptation coupée : rien ne bloque.
        #expect(allowsIncrease(.measured(score: 80), adaptation: false, pain: 0))
    }

    @Test func disabledAdaptationAlwaysAllowsTheIncrease() {
        #expect(allowsIncrease(.measured(score: 30), adaptation: false, original: true))
        #expect(allowsIncrease(.estimated(score: 50), adaptation: false))
    }
}
