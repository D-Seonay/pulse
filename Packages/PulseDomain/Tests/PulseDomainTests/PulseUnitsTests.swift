import Foundation
@testable import PulseDomain
import Testing

/// Serialized: one test sets the app's unit, which others read.
@Suite("Display units", .serialized)
struct PulseUnitsTests {
    private let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric)
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)
    private let imperial = PulseUnits(weightUnit: .kg, measurementSystem: .us)

    @Test("kilos: decimal comma, no superfluous decimal")
    func kilograms() {
        #expect(metric.weight(82.5, maxFractionDigits: 1) == "82,5 kg")
        #expect(metric.weight(80, maxFractionDigits: 2) == "80 kg")
        #expect(metric.weight(1.25, maxFractionDigits: 2) == "1,25 kg")
        #expect(metric.weightNumber(62.5, maxFractionDigits: 1) == "62,5")
        #expect(metric.weightSymbol == "kg")
    }

    @Test("grouped kilos: narrow no-break space between thousands")
    func groupedKilograms() {
        #expect(metric.weight(12_450, maxFractionDigits: 1, grouped: true) == "12\u{202F}450 kg")
        #expect(metric.weight(12_450, maxFractionDigits: 1) == "12450 kg")
    }

    @Test("pounds: conversion on display, back to kilos on input")
    func poundsConversion() {
        #expect(pounds.weight(100, maxFractionDigits: 1) == "220,5 lb")
        #expect(pounds.weightSymbol == "lb")
        #expect(abs(pounds.displayedWeight(kilograms: 100) - 220.462_262) < 0.000_1)
        #expect(abs(pounds.kilograms(displayed: 220.462_262_185) - 100) < 0.000_001)
        #expect(metric.kilograms(displayed: 82.5) == 82.5)
    }

    @Test("kilometers")
    func kilometres() {
        #expect(metric.distance(meters: 8_420, maxFractionDigits: 2) == "8,42 km")
        #expect(metric.distance(meters: 5_000, maxFractionDigits: 1) == "5 km")
        #expect(metric.distanceNumber(meters: 7_500, maxFractionDigits: 1) == "7,5")
        #expect(metric.distanceSymbol == "km")
        #expect(metric.meters(displayed: 7.5) == 7_500)
    }

    @Test("miles, based on the region measurement system")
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
        // Weight follows the profile, not the region.
        #expect(imperial.weight(80, maxFractionDigits: 1) == "80 kg")
    }

    @Test("pace in min/km")
    func paceKilometres() {
        #expect(metric.pace(secondsPerKilometer: 329) == "5'29\"/km")
        #expect(metric.pace(secondsPerKilometer: 305) == "5'05\"/km")
        #expect(metric.paceSeconds(secondsPerKilometer: 329) == 329)
        #expect(metric.paceSuffix == "/km")
    }

    @Test("pace in min/mi")
    func paceMiles() {
        #expect(imperial.paceSeconds(secondsPerKilometer: 329) == 529)
        #expect(imperial.pace(secondsPerKilometer: 329) == "8'49\"/mi")
        #expect(imperial.paceSuffix == "/mi")
    }

    @Test("a non-finite value is displayed « — », without a unit")
    func nonFinite() {
        #expect(metric.weight(.nan, maxFractionDigits: 1) == "\u{2014}")
        #expect(metric.distance(meters: .infinity, maxFractionDigits: 1) == "\u{2014}")
    }

    @Test("the app is in kilos until a unit is set, the distance follows the region")
    func currentDefaultsToKilograms() {
        #expect(PulseUnits.current.weightUnit == .kg)
        #expect(PulseUnits.current.distanceUnit == PulseUnits(measurementSystem: Locale.autoupdatingCurrent.measurementSystem).distanceUnit)
    }

    @Test("setWeightUnit sets the weight unit of the app")
    func settingTheWeightUnit() {
        let previous = PulseUnits.current.weightUnit
        defer { PulseUnits.setWeightUnit(previous) }
        PulseUnits.setWeightUnit(.lb)
        #expect(PulseUnits.current.weightUnit == .lb)
        #expect(PulseUnits.current.weight(100, maxFractionDigits: 1) == "220,5 lb")
    }

    @Test("a scope replaces the units of the app")
    func scopedUnits() {
        PulseUnits.$scoped.withValue(pounds) {
            #expect(PulseUnits.current == pounds)
        }
        #expect(PulseUnits.current.weightUnit == .kg)
    }

    @Test("pounds: to the quarter or the tenth of a pound, a load entered in pounds reads back rounded")
    func poundsRounding() {
        // 135 lb stored in kilograms, then rounded to the hundredth of a kilo by the engine: 134.99 lb.
        let stored = pounds.kilograms(displayed: 135)
        #expect(pounds.weight(stored, maxFractionDigits: 2) == "135 lb")
        #expect(pounds.weight(61.23, maxFractionDigits: 2) == "135 lb")
        #expect(pounds.weightNumber(61.23, maxFractionDigits: 2) == "135")
        #expect(pounds.weight(1.25, maxFractionDigits: 2) == "2,75 lb")
        // A load entered in kilograms reads to the tenth of a pound, even with two decimals allowed.
        #expect(pounds.weight(100, maxFractionDigits: 2) == "220,5 lb")
        // A 1.25 lb micro plate keeps its two decimals.
        #expect(pounds.weight(pounds.kilograms(displayed: 1.25), maxFractionDigits: 2) == "1,25 lb")
        #expect(pounds.editableWeight(kilograms: pounds.kilograms(displayed: 1.25)) == 1.25)
        #expect(pounds.editableWeight(kilograms: 61.23) == 135)
        #expect(metric.editableWeight(kilograms: 62.5) == 62.5)
        #expect(pounds.displayedWeightText(137.5, maxFractionDigits: 2) == "137,5 lb")
        #expect(metric.weightFractionDigits(2) == 2 && pounds.weightFractionDigits(2) == 2)
    }

    @Test("input round trips: pounds ↔ kilos, miles ↔ meters")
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

    @Test("displayed increment: as is in kilos, to the quarter pound in pounds")
    func displayedIncrement() {
        #expect(metric.displayedIncrement(kilograms: 2.5) == 2.5)
        // To the quarter pound: a step left in kilograms reads as the engine adds it.
        #expect(pounds.displayedIncrement(kilograms: 2.5) == 5.5)
        #expect(pounds.displayedIncrement(kilograms: 1.25) == 2.75)
        #expect(pounds.displayedIncrement(kilograms: pounds.kilograms(displayed: 5.25)) == 5.25)
        #expect(pounds.displayedIncrement(kilograms: pounds.kilograms(displayed: 10)) == 10)
        #expect(pounds.displayedIncrement(kilograms: 0.25) == 0.5)
    }

    @Test("the distance follows the locale measurement system")
    func distanceFromLocale() {
        let american = PulseUnits(weightUnit: .lb, measurementSystem: Locale(identifier: "en_US").measurementSystem)
        #expect(american.distanceUnit == .mi)
        #expect(american.weight(100, maxFractionDigits: 1) == "220,5 lb")
        #expect(PulseUnits(measurementSystem: Locale(identifier: "fr_FR").measurementSystem).distanceUnit == .km)
    }
}
