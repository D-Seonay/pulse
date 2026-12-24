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

    /// A calibration in progress no longer blocks the increase (issue #201): a watch worn three nights a week never finishes
    /// it. It counts as a missing factor: the day's category decides.
    @Test func calibrationFollowsTheCategoryLikeAMissingFactor() {
        #expect(allowsIncrease(.measured(score: 95, calibrating: 1)))
        #expect(allowsIncrease(.measured(score: 65, calibrating: 13)))
        #expect(allowsIncrease(.measured(score: 72, missing: [.hrv], calibrating: 0)))
        #expect(!allowsIncrease(.measured(score: 55, calibrating: 8)))
        #expect(!allowsIncrease(.measured(score: 30, calibrating: 8)))
        #expect(!allowsIncrease(.measured(score: 80, calibrating: 8), original: true))
    }

    /// A score estimated by the check-in follows its category too: an unfavorable feeling blocks, a good one does not.
    @Test func anEstimatedScoreFollowsItsCategory() {
        #expect(allowsIncrease(.estimated(score: 92), pain: 4))
        #expect(allowsIncrease(.estimated(score: 65), pain: 2))
        #expect(!allowsIncrease(.estimated(score: 55), pain: 4))
        #expect(!allowsIncrease(.estimated(score: 30), pain: 4))
    }

    /// The check-in weights pain at 35%: sleep and motivation at best, « Douleur aiguë » gives 65 and « Marquées » 74, two
    /// normal scores. Acute or marked pain therefore blocks the increase of an estimated score; « Modérées » lets it through.
    @Test func aMarkedPainBlocksTheIncreaseOfAnEstimatedScore() {
        let acute = CheckInScorer.score(CheckInAnswers(sleep: 4, pain: 0, motivation: 4))
        let marked = CheckInScorer.score(CheckInAnswers(sleep: 4, pain: 1, motivation: 4))
        #expect(acute == 65 && marked == 74)
        #expect(!allowsIncrease(.estimated(score: acute), pain: 0))
        #expect(!allowsIncrease(.estimated(score: marked), pain: 1))
        #expect(allowsIncrease(.estimated(score: 83), pain: 2))
        // Without the answer, an estimated score raises nothing: the pain is not known.
        #expect(!allowsIncrease(.estimated(score: 92)))
        // Adaptation off: nothing blocks.
        #expect(allowsIncrease(.estimated(score: 65), adaptation: false, pain: 0))
    }

    /// On a measured day, the check-in moves the score by only ± 5 points: acute pain leaves a normal 80. « Douleur aiguë »
    /// therefore blocks the increase of a measured score (#273); « Marquées » does not (heavy leg soreness must not block the
    /// upper body), nor does « Modérées » and beyond.
    @Test func anAcutePainBlocksTheIncreaseOfAMeasuredScore() {
        #expect(!allowsIncrease(.measured(score: 80), pain: 0))
        #expect(!allowsIncrease(.measured(score: 95), pain: 0))
        #expect(allowsIncrease(.measured(score: 95), pain: 1))
        #expect(allowsIncrease(.measured(score: 80), pain: 2))
        #expect(allowsIncrease(.measured(score: 80), pain: 4))
        // Without a check-in, a measured score follows its category: the measurement is enough.
        #expect(allowsIncrease(.measured(score: 80)))
        // Adaptation off: nothing blocks.
        #expect(allowsIncrease(.measured(score: 80), adaptation: false, pain: 0))
    }

    @Test func disabledAdaptationAlwaysAllowsTheIncrease() {
        #expect(allowsIncrease(.measured(score: 30), adaptation: false, original: true))
        #expect(allowsIncrease(.estimated(score: 50), adaptation: false))
    }
}
