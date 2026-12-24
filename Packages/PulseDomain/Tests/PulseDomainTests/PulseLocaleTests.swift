import Foundation
@testable import PulseDomain
import Testing

/// The app locale (#95) and units in English: US-style numbers, pace as « 8:49/mi », English singular.
@Suite("App locale")
struct PulseLocaleTests {
    private let english = Locale(identifier: "en_US")
    private let french = Locale(identifier: "fr_FR")

    @Test("in English: decimal point, thousands comma")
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

    @Test("in English: the pace reads as minutes:seconds per mile")
    func englishPace() {
        let imperial = PulseUnits(weightUnit: .lb, measurementSystem: .us, locale: english)
        #expect(imperial.pace(secondsPerKilometer: 329) == "8:49/mi")
        #expect(imperial.paceClock(seconds: 305) == "5:05")
        let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: english)
        #expect(metric.pace(secondsPerKilometer: 329) == "5:29/km")
    }

    @Test("in French, the pace keeps its minutes and seconds in apostrophes")
    func frenchPace() {
        let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: french)
        #expect(metric.pace(secondsPerKilometer: 329) == "5'29\"/km")
        #expect(metric.weight(12_450, maxFractionDigits: 1, grouped: true) == "12\u{202F}450 kg")
    }

    @Test("the singular: under 2 in French, for 1 only in English")
    func singular() {
        #expect(PulseLocale.takesSingular(1.5, locale: french))
        #expect(PulseLocale.takesSingular(0, locale: french))
        #expect(!PulseLocale.takesSingular(2, locale: french))
        #expect(PulseLocale.takesSingular(1, locale: english))
        #expect(!PulseLocale.takesSingular(1.5, locale: english))
        #expect(!PulseLocale.takesSingular(0, locale: english))
    }

    @Test("the interface language replaces the system one when they differ, the region stays")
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

    @Test("a localized content text: English in English when it exists, French otherwise")
    func localizedText() {
        let text = LocalizedText(fr: "Développé couché", en: "Bench Press")
        #expect(text.localized(for: english) == "Bench Press")
        #expect(text.localized(for: french) == "Développé couché")
        #expect(LocalizedText(fr: "Jambes").localized(for: english) == "Jambes")
        let list = LocalizedList(fr: ["Un", "Deux"], en: ["One", "Two"])
        #expect(list.localized(for: english) == ["One", "Two"])
        #expect(list.localized(for: french) == ["Un", "Deux"])
    }

    @Test("the test process is in French, France region")
    func testProcessIsFrench() {
        #expect(PulseLocale.isFrench())
        #expect(PulseUnits(weightUnit: .kg, measurementSystem: .metric).weight(62.5, maxFractionDigits: 1) == "62,5 kg")
    }

    @Test("in French, France writing whatever the region, the measurement system and week of the region")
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
