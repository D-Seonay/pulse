import Foundation
@testable import PulseDomain
import Testing

/// En série : un test pose l'unité de l'app, que d'autres lisent.
@Suite("Unités d'affichage", .serialized)
struct PulseUnitsTests {
    private let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric)
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)
    private let imperial = PulseUnits(weightUnit: .kg, measurementSystem: .us)

    @Test("kilos : virgule décimale, aucune décimale superflue")
    func kilograms() {
        #expect(metric.weight(82.5, maxFractionDigits: 1) == "82,5 kg")
        #expect(metric.weight(80, maxFractionDigits: 2) == "80 kg")
        #expect(metric.weight(1.25, maxFractionDigits: 2) == "1,25 kg")
        #expect(metric.weightNumber(62.5, maxFractionDigits: 1) == "62,5")
        #expect(metric.weightSymbol == "kg")
    }

    @Test("kilos groupés : espace fine insécable entre les milliers")
    func groupedKilograms() {
        #expect(metric.weight(12_450, maxFractionDigits: 1, grouped: true) == "12\u{202F}450 kg")
        #expect(metric.weight(12_450, maxFractionDigits: 1) == "12450 kg")
    }

    @Test("livres : conversion à l'affichage, retour en kilos à la saisie")
    func poundsConversion() {
        #expect(pounds.weight(100, maxFractionDigits: 1) == "220,5 lb")
        #expect(pounds.weightSymbol == "lb")
        #expect(abs(pounds.displayedWeight(kilograms: 100) - 220.462_262) < 0.000_1)
        #expect(abs(pounds.kilograms(displayed: 220.462_262_185) - 100) < 0.000_001)
        #expect(metric.kilograms(displayed: 82.5) == 82.5)
    }

    @Test("kilomètres")
    func kilometres() {
        #expect(metric.distance(meters: 8_420, maxFractionDigits: 2) == "8,42 km")
        #expect(metric.distance(meters: 5_000, maxFractionDigits: 1) == "5 km")
        #expect(metric.distanceNumber(meters: 7_500, maxFractionDigits: 1) == "7,5")
        #expect(metric.distanceSymbol == "km")
        #expect(metric.meters(displayed: 7.5) == 7_500)
    }

    @Test("miles, d'après le système de mesure de la région")
    func miles() {
        #expect(imperial.distanceUnit == .mi)
        #expect(PulseUnits(weightUnit: .kg, measurementSystem: .uk).distanceUnit == .mi)
        #expect(imperial.distance(meters: 8_420, maxFractionDigits: 2) == "5,23 mi")
        #expect(imperial.distanceSymbol == "mi")
        #expect(imperial.meters(displayed: 1) == 1_609.344)
        #expect(abs(imperial.displayedDistance(kilometres: 1.609_344) - 1) < 0.000_001)
        #expect(metric.displayedDistance(kilometres: 7.5) == 7.5)
        #expect(metric.distance(kilometres: 7.5, maxFractionDigits: 1) == "7,5 km")
        #expect(imperial.distance(kilometres: 10, maxFractionDigits: 1) == "6,2 mi")
        // Le poids suit le profil, pas la région.
        #expect(imperial.weight(80, maxFractionDigits: 1) == "80 kg")
    }

    @Test("allure en min/km")
    func paceKilometres() {
        #expect(metric.pace(secondsPerKilometer: 329) == "5'29\"/km")
        #expect(metric.pace(secondsPerKilometer: 305) == "5'05\"/km")
        #expect(metric.paceSeconds(secondsPerKilometer: 329) == 329)
        #expect(metric.paceSuffix == "/km")
    }

    @Test("allure en min/mi")
    func paceMiles() {
        #expect(imperial.paceSeconds(secondsPerKilometer: 329) == 529)
        #expect(imperial.pace(secondsPerKilometer: 329) == "8'49\"/mi")
        #expect(imperial.paceSuffix == "/mi")
    }

    @Test("une valeur non finie s'affiche « — », sans unité")
    func nonFinite() {
        #expect(metric.weight(.nan, maxFractionDigits: 1) == "\u{2014}")
        #expect(metric.distance(meters: .infinity, maxFractionDigits: 1) == "\u{2014}")
    }

    @Test("l'app est en kilos tant qu'aucune unité n'est posée, la distance suit la région")
    func currentDefaultsToKilograms() {
        #expect(PulseUnits.current.weightUnit == .kg)
        #expect(PulseUnits.current.distanceUnit == PulseUnits(measurementSystem: Locale.autoupdatingCurrent.measurementSystem).distanceUnit)
    }

    @Test("setWeightUnit pose l'unité de poids de l'app")
    func settingTheWeightUnit() {
        let previous = PulseUnits.current.weightUnit
        defer { PulseUnits.setWeightUnit(previous) }
        PulseUnits.setWeightUnit(.lb)
        #expect(PulseUnits.current.weightUnit == .lb)
        #expect(PulseUnits.current.weight(100, maxFractionDigits: 1) == "220,5 lb")
    }

    @Test("une portée remplace les unités de l'app")
    func scopedUnits() {
        PulseUnits.$scoped.withValue(pounds) {
            #expect(PulseUnits.current == pounds)
        }
        #expect(PulseUnits.current.weightUnit == .kg)
    }

    @Test("livres : au quart ou au dixième de livre, une charge saisie en livres se relit ronde")
    func poundsRounding() {
        // 135 lb stockées en kilos, puis arrondies au centième de kilo par le moteur : 134,99 lb.
        let stored = pounds.kilograms(displayed: 135)
        #expect(pounds.weight(stored, maxFractionDigits: 2) == "135 lb")
        #expect(pounds.weight(61.23, maxFractionDigits: 2) == "135 lb")
        #expect(pounds.weightNumber(61.23, maxFractionDigits: 2) == "135")
        #expect(pounds.weight(1.25, maxFractionDigits: 2) == "2,75 lb")
        // Une charge entrée en kilos se lit au dixième de livre, même avec deux décimales permises.
        #expect(pounds.weight(100, maxFractionDigits: 2) == "220,5 lb")
        // Un micro-disque de 1,25 lb garde ses deux décimales.
        #expect(pounds.weight(pounds.kilograms(displayed: 1.25), maxFractionDigits: 2) == "1,25 lb")
        #expect(pounds.editableWeight(kilograms: pounds.kilograms(displayed: 1.25)) == 1.25)
        #expect(pounds.editableWeight(kilograms: 61.23) == 135)
        #expect(metric.editableWeight(kilograms: 62.5) == 62.5)
        #expect(pounds.displayedWeightText(137.5, maxFractionDigits: 2) == "137,5 lb")
        #expect(metric.weightFractionDigits(2) == 2 && pounds.weightFractionDigits(2) == 2)
    }

    @Test("allers-retours de saisie : livres ↔ kilos, miles ↔ mètres")
    func inputRoundTrips() {
        for value in [45.0, 135, 2.5, 315.5] {
            #expect(abs(pounds.displayedWeight(kilograms: pounds.kilograms(displayed: value)) - value) < 0.000_000_1)
        }
        for value in [1.0, 3.1, 26.2] {
            #expect(abs(imperial.displayedDistance(meters: imperial.meters(displayed: value)) - value) < 0.000_000_1)
            #expect(abs(imperial.displayedDistance(kilometres: imperial.kilometres(displayed: value)) - value) < 0.000_000_1)
        }
        #expect(metric.kilometres(displayed: 7.5) == 7.5)
        #expect(metric.splitMeters == 1_000 && imperial.splitMeters == 1_609.344)
    }

    @Test("incrément affiché : tel quel en kilos, au quart de livre en livres")
    func displayedIncrement() {
        #expect(metric.displayedIncrement(kilograms: 2.5) == 2.5)
        // Au quart de livre : un pas resté en kilos se lit tel que le moteur l'ajoute.
        #expect(pounds.displayedIncrement(kilograms: 2.5) == 5.5)
        #expect(pounds.displayedIncrement(kilograms: 1.25) == 2.75)
        #expect(pounds.displayedIncrement(kilograms: pounds.kilograms(displayed: 5.25)) == 5.25)
        #expect(pounds.displayedIncrement(kilograms: pounds.kilograms(displayed: 10)) == 10)
        #expect(pounds.displayedIncrement(kilograms: 0.25) == 0.5)
    }

    @Test("la distance suit le système de mesure de la locale")
    func distanceFromLocale() {
        let american = PulseUnits(weightUnit: .lb, measurementSystem: Locale(identifier: "en_US").measurementSystem)
        #expect(american.distanceUnit == .mi)
        #expect(american.weight(100, maxFractionDigits: 1) == "220,5 lb")
        #expect(PulseUnits(measurementSystem: Locale(identifier: "fr_FR").measurementSystem).distanceUnit == .km)
    }
}
