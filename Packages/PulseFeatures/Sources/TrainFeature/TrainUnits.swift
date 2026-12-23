import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The load and distance inputs of the Train tab, in the displayed unit (kilos or pounds, kilometers or miles). Everything
/// stays stored in kilos and kilometers: these pure functions convert on the way into and out of the fields.
enum TrainUnits {
    // MARK: Load

    /// The starting value of a load field: the stored load in the displayed unit, rounded the way it is displayed.
    static func displayedWeight(_ kilograms: Double?, units: PulseUnits) -> Double? {
        kilograms.map { units.editableWeight(kilograms: $0) }
    }

    /// The load to store after an input in the displayed unit. An input equal to the starting value keeps the stored load
    /// as is: reading « 135 » lb again does not rewrite 61.23 kg as 61.235 kg (and does not count as a correction).
    static func storedWeight(displayed value: Double?, previous kilograms: Double?, units: PulseUnits) -> Double? {
        if value == displayedWeight(kilograms, units: units) { return kilograms }
        return value.map { units.kilograms(displayed: $0) }
    }

    /// A load field bound to a load stored in kilos.
    static func weightBinding(_ kilograms: Binding<Double?>, units: PulseUnits) -> Binding<Double?> {
        Binding(get: { displayedWeight(kilograms.wrappedValue, units: units) },
                set: { kilograms.wrappedValue = storedWeight(displayed: $0, previous: kilograms.wrappedValue, units: units) })
    }

    /// The format of a load field: two decimals at most.
    static func weightFormat(units: PulseUnits) -> FloatingPointFormatStyle<Double> {
        .number.precision(.fractionLength(0...units.weightFractionDigits(2)))
    }

    /// « 100 kg × 5 », « 225 lb × 5 »: the long-term goal example, a round load in the displayed unit.
    static func goalExample(units: PulseUnits) -> String {
        let example = units.weightUnit == .kg ? 100.0 : 225
        return "\(units.displayedWeightText(example, maxFractionDigits: 0)) × 5"
    }

    // MARK: Increment

    /// The step of the increment setting, in the displayed unit: a quarter kilo or a quarter pound.
    static let incrementStep = 0.25

    /// The increment bounds in the displayed unit: from 0.25 to 20 kg, from 0.5 to 44 lb.
    static func incrementRange(units: PulseUnits) -> ClosedRange<Double> {
        let range = IncrementStore.range
        guard units.weightUnit == .lb else { return range }
        let low = (units.displayedWeight(kilograms: range.lowerBound) / incrementStep).rounded(.up) * incrementStep
        let high = (units.displayedWeight(kilograms: range.upperBound) / incrementStep).rounded(.down) * incrementStep
        return low...high
    }

    /// The increment in the displayed unit: 2.5 kg makes 5 lb.
    static func displayedIncrement(_ kilograms: Double, units: PulseUnits) -> Double {
        units.displayedIncrement(kilograms: kilograms)
    }

    /// « 2,5 kg », « 5 lb ».
    static func incrementText(_ kilograms: Double, units: PulseUnits) -> String {
        units.displayedWeightText(displayedIncrement(kilograms, units: units), maxFractionDigits: 2)
    }

    /// « 2,5 kilos », « 5 livres ».
    static func incrementSpoken(_ kilograms: Double, units: PulseUnits) -> String {
        PulseSpoken.displayedWeight(displayedIncrement(kilograms, units: units), units: units)
    }

    /// The increment bound to an increment stored in kilos, in the displayed unit. A displayed value left unchanged keeps the
    /// stored increment.
    static func incrementBinding(_ kilograms: Binding<Double>, units: PulseUnits) -> Binding<Double> {
        Binding(get: { displayedIncrement(kilograms.wrappedValue, units: units) }, set: { value in
            guard value != displayedIncrement(kilograms.wrappedValue, units: units) else { return }
            kilograms.wrappedValue = units.kilograms(displayed: value)
        })
    }

    // MARK: Distance

    /// The step of a distance goal: one kilometer or one mile.
    static let distanceStep = 1.0

    /// The bounds of a distance goal in the displayed unit: from 1 to 60 km, from 1 to 37 mi.
    static func distanceRange(units: PulseUnits) -> ClosedRange<Double> {
        let range = RunDayRules.kilometres
        guard units.distanceUnit == .mi else { return range }
        return range.lowerBound...units.displayedDistance(kilometres: range.upperBound).rounded(.down)
    }

    /// The value of the distance setting: kilometers as they are, whole miles (5 km is set from 3 mi).
    static func displayedDistance(kilometres: Double, units: PulseUnits) -> Double {
        units.distanceUnit == .km ? kilometres : units.displayedDistance(kilometres: kilometres).rounded()
    }

    /// A distance set in the displayed unit, in kilometers for storage.
    static func storedKilometres(displayed value: Double, units: PulseUnits) -> Double {
        units.kilometres(displayed: value)
    }
}
