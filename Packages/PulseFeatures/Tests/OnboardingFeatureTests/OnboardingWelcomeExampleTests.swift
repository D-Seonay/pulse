@testable import OnboardingFeature
import PulseDomain
import Testing

/// L'exemple de l'écran de bienvenue : un score de fatigue modérée, la catégorie où le moteur allège vraiment une séance.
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
