@testable import CheckInFeature
import PulseDomain
import Testing

/// La bannière du check-in : elle ne parle de montre qu'à quelqu'un dont Pulse a déjà demandé l'accès à Apple Santé.
struct CheckInBannerTests {
    @Test func theBannerAsksAboutTheWatchOnceHealthAccessWasRequested() {
        let banner = CheckInText.banner(healthRequested: true)
        #expect(banner.title == "Pas de données de nuit")
        #expect(banner.message == "Montre déchargée ou non portée ? Trois questions suffisent pour estimer ta récupération.")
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
