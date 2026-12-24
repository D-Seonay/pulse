@testable import CheckInFeature
import PulseDomain
import Testing

/// The check-in banner: it mentions a watch only to someone whose Apple Health access Pulse has already asked for.
struct CheckInBannerTests {
    @Test func theBannerAsksAboutTheWatchOnceHealthAccessWasRequested() {
        let banner = CheckInText.banner(healthRequested: true)
        #expect(banner.title == "Pas de données de nuit")
        #expect(banner.message == "Montre déchargée ou non portée, ou accès à Apple Santé coupé ? "
            + "Trois questions suffisent pour estimer ta récupération.")
    }

    /// With no signal at all, access may have been cut: the banner offers the diagnosis. With a signal received, or Apple
    /// Health never asked, it does not offer it.
    @Test func theBannerOffersTheAccessCheckOnlyWithoutAnySignal() {
        #expect(CheckInText.offersAccessCheck(healthRequested: true, missing: Factor.allCases))
        #expect(!CheckInText.offersAccessCheck(healthRequested: true, missing: [.restingHeartRate, .sleep]))
        #expect(!CheckInText.offersAccessCheck(healthRequested: false, missing: Factor.allCases))
    }

    @Test func theDismissLinkNamesAppleHealthWhenItIsNotConnected() {
        #expect(CheckInText.dismissLabel(healthRequested: false) == "Continuer sans Apple Santé")
        #expect(CheckInText.dismissLabel(healthRequested: true) == "Je n'ai pas de montre")
    }

    @Test func theBannerSaysWhatWasReceivedWhenTheNightIsMissing() {
        let banner = CheckInText.banner(healthRequested: true, missing: [.restingHeartRate, .sleep])
        #expect(banner.title == "Données de nuit incomplètes")
        #expect(banner.message == "Pulse a reçu ta variabilité cardiaque, mais pas de nuit complète (3 h de sommeil au moins). "
            + "Trois questions suffisent pour estimer ta récupération.")
        #expect(!banner.message.contains("Montre"))
        #expect(CheckInText.bannerSymbol(healthRequested: true, missing: [.restingHeartRate, .sleep]) == "bed.double")
    }

    @Test func theBannerKeepsTheWatchQuestionWithoutAnySignal() {
        #expect(CheckInText.banner(healthRequested: true, missing: Factor.allCases).title == "Pas de données de nuit")
        #expect(CheckInText.bannerSymbol(healthRequested: true, missing: Factor.allCases) == "applewatch.slash")
        #expect(CheckInText.bannerSymbol(healthRequested: false) == "heart.text.square")
    }

    @Test func theBannerOffersHealthWhenAccessWasNeverRequested() {
        let banner = CheckInText.banner(healthRequested: false)
        #expect(banner.title == "Apple Santé n'est pas connecté")
        #expect(!banner.message.contains("Montre"))
        #expect(banner.message.contains("Trois questions suffisent"))
    }

    @Test func sayingThereIsNoWatchHidesTheBanner() {
        #expect(CheckInText.showsBanner(noWatch: false))
        #expect(!CheckInText.showsBanner(noWatch: true))
    }

    @Test func theNoteSaysWhatAnEstimatedScoreChangesForLoads() {
        #expect(CheckInText.increaseNote
            == "Avec un score estimé, les charges ne montent ni un jour de fatigue, ni avec des douleurs marquées ou aiguës.")
    }
}
