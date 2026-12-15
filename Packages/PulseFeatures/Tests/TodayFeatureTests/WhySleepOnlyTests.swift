import PulseDomain
import Testing
@testable import TodayFeature

/// L'écran « Pourquoi » d'un score mesuré sur le sommeil seul, sans VFC ni FC de repos.
struct WhySleepOnlyTests {
    /// Ni VFC ni FC de repos : le score repose sur le sommeil seul, et la lecture le dit.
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
