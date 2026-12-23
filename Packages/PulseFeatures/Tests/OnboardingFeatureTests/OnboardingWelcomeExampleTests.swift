@testable import OnboardingFeature
import PulseDomain
import Testing

/// The welcome screen example: a moderate fatigue score, the category where the engine really lightens a session.
struct OnboardingWelcomeExampleTests {
    @Test func theExampleIsADayTheEngineLightens() {
        #expect(WelcomeExample.category == .moderateFatigue)
        #expect(RecoveryCategory(score: WelcomeExample.score) == WelcomeExample.category)
    }

    @Test func theExampleIsReadAsOneSentenceAndSaysItIsAnExample() {
        #expect(WelcomeExample.accessibilityLabel
            == "Exemple : récupération 58 sur 100, fatigue modérée. Séance du jour allégée : moins de séries, repos plus longs.")
    }
}
