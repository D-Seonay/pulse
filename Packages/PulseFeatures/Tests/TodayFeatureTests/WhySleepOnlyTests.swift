import PulseDomain
import Testing
@testable import TodayFeature

/// The « Pourquoi » screen of a score measured on sleep alone, without HRV or resting heart rate.
struct WhySleepOnlyTests {
    /// Neither HRV nor resting heart rate: the score rests on sleep alone, and the reading says so.
    @Test func sleepOnlyScoreIsSaid() throws {
        let night = WhyFixture.recovery(score: 56) {
            $0.hrvScore = nil
            $0.sdnnMs = nil
            $0.sdnnBaselineMs = nil
            $0.restingHeartRateScore = nil
            $0.restingHeartRate = nil
            $0.restingHeartRateBaseline = nil
            $0.missingFactors = [.hrv, .restingHeartRate]
        }
        let content = try WhyFixture.content(night)
        #expect(content.reading.contains("Pas de variabilité ni de fréquence au repos cette nuit : le score repose sur ton "
            + "sommeil seul. Une montre portée la nuit l'affine."))
        #expect(content.signals.map(\.title) == ["Sommeil"])
        #expect(content.formula == "Score = 100 % × 56 = 56")
    }
}
