import Foundation
@testable import PulseDomain
import Testing

/// La locale de l'app (#95) et les unités en anglais : nombres à l'américaine, allure en « 8:49/mi », singulier anglais.
@Suite("Locale de l'app")
struct PulseLocaleTests {
    private let english = Locale(identifier: "en_US")
    private let french = Locale(identifier: "fr_FR")

    @Test("en anglais : point décimal, virgule des milliers")
    func englishWeights() {
        let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: english)
        #expect(metric.weight(62.5, maxFractionDigits: 1) == "62.5 kg")
        #expect(metric.weight(12_450, maxFractionDigits: 1, grouped: true) == "12,450 kg")
        #expect(metric.weightNumber(1_250, maxFractionDigits: 0, grouped: true) == "1,250")
        let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .us, locale: english)
        #expect(pounds.displayedWeightText(135, maxFractionDigits: 2) == "135 lb")
        #expect(pounds.weight(100, maxFractionDigits: 1) == "220.5 lb")
        #expect(pounds.distance(meters: 8_420, maxFractionDigits: 2) == "5.23 mi")
    }

    @Test("en anglais : l'allure se lit en minutes:secondes par mile")
    func englishPace() {
        let imperial = PulseUnits(weightUnit: .lb, measurementSystem: .us, locale: english)
        #expect(imperial.pace(secondsPerKilometer: 329) == "8:49/mi")
        #expect(imperial.paceClock(seconds: 305) == "5:05")
        let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: english)
        #expect(metric.pace(secondsPerKilometer: 329) == "5:29/km")
    }

    @Test("en français, l'allure garde ses minutes et secondes en apostrophes")
    func frenchPace() {
        let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: french)
        #expect(metric.pace(secondsPerKilometer: 329) == "5'29\"/km")
        #expect(metric.weight(12_450, maxFractionDigits: 1, grouped: true) == "12\u{202F}450 kg")
    }

    @Test("le singulier : sous 2 en français, pour 1 seulement en anglais")
    func singular() {
        #expect(PulseLocale.takesSingular(1.5, locale: french))
        #expect(PulseLocale.takesSingular(0, locale: french))
        #expect(!PulseLocale.takesSingular(2, locale: french))
        #expect(PulseLocale.takesSingular(1, locale: english))
        #expect(!PulseLocale.takesSingular(1.5, locale: english))
        #expect(!PulseLocale.takesSingular(0, locale: english))
    }

    @Test("la langue de l'interface remplace celle du système quand elles diffèrent, la région reste")
    func resolvedLocale() {
        let german = Locale(identifier: "de_DE")
        let resolved = PulseLocale.resolved(system: german, interfaceLanguage: "en", hasLocalizations: true)
        #expect(resolved.language.languageCode == .english)
        #expect(resolved.region == .germany)
        let same = PulseLocale.resolved(system: french, interfaceLanguage: "fr", hasLocalizations: true)
        #expect(same.identifier == french.identifier)
        let tool = PulseLocale.resolved(system: german, interfaceLanguage: "en", hasLocalizations: false)
        #expect(tool.identifier == german.identifier)
    }

    @Test("un texte localisé du contenu : l'anglais en anglais quand il existe, le français sinon")
    func localizedText() {
        let text = LocalizedText(fr: "Développé couché", en: "Bench Press")
        #expect(text.localized(for: english) == "Bench Press")
        #expect(text.localized(for: french) == "Développé couché")
        #expect(LocalizedText(fr: "Jambes").localized(for: english) == "Jambes")
        let list = LocalizedList(fr: ["Un", "Deux"], en: ["One", "Two"])
        #expect(list.localized(for: english) == ["One", "Two"])
        #expect(list.localized(for: french) == ["Un", "Deux"])
    }

    @Test("le processus de test est en français, région France")
    func testProcessIsFrench() {
        #expect(PulseLocale.isFrench())
        #expect(PulseUnits(weightUnit: .kg, measurementSystem: .metric).weight(62.5, maxFractionDigits: 1) == "62,5 kg")
    }

    @Test("en français, l'écriture de France quelle que soit la région, la mesure et la semaine de la région")
    func frenchKeepsFrenchStyleInAnyRegion() {
        let swiss = PulseLocale.frenchStyled(Locale(identifier: "fr_CH"))
        #expect(12_450.5.formatted(.number.locale(swiss)) == 12_450.5.formatted(.number.locale(Locale(identifier: "fr_FR"))))
        let american = PulseLocale.frenchStyled(Locale(identifier: "fr_US@hours=h12"))
        #expect(american.measurementSystem == .us)
        #expect(american.hourCycle == .zeroToTwentyThree)
        #expect(62.5.formatted(.number.locale(american)) == "62,5")
        let canadian = PulseLocale.frenchStyled(Locale(identifier: "fr_CA"))
        #expect(canadian.firstDayOfWeek == Locale(identifier: "fr_CA").firstDayOfWeek)
    }
}
