import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The profile's weight inputs (weigh-in, increments, bars, plates) in the displayed unit: kilograms or pounds. Everything
/// stays stored in kilograms; these pure functions convert both ways, and give the bounds and steps of each unit.
enum ProfileUnits {
    // MARK: Weigh-in

    /// The typed weight, in the displayed unit: « 78,4 » or « 78.4 », surrounding spaces ignored; `nil` if empty or unreadable.
    static func typedValue(_ text: String) -> Double? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(text), value.isFinite else { return nil }
        return value
    }

    /// The starting text of a stored weight: « 78,4 » in kilograms, « 172,8 » in pounds (one decimal).
    static func weightText(kilograms: Double, units: PulseUnits) -> String {
        units.displayedWeightNumber(units.editableWeight(kilograms: kilograms), maxFractionDigits: 2)
    }

    /// The grayed example of the weigh-in field, 78.4 kg in the displayed unit: « 78,4 » in kilograms, « 172,8 » in pounds, with
    /// the language's decimal separator (« 78.4 » in English).
    static func weighInPrompt(units: PulseUnits) -> String {
        units.displayedWeightNumber(units.displayedWeight(kilograms: 78.4), maxFractionDigits: 1)
    }

    /// The bounds of a weigh-in in the displayed unit: 20 and 400 in kilograms; rounded inward in pounds (45 and 881), so that an
    /// announced value really is valid.
    static func weighInBounds(units: PulseUnits) -> (low: Double, high: Double) {
        let range = BodyService.weightRange
        guard units.weightUnit == .lb else { return (range.lowerBound, range.upperBound) }
        return (units.displayedWeight(kilograms: range.lowerBound).rounded(.up),
                units.displayedWeight(kilograms: range.upperBound).rounded(.down))
    }

    /// « Entre un poids entre 20 et 400 kilos. », « … entre 45 et 881 livres. »
    static func invalidWeightMessage(units: PulseUnits) -> String {
        let bounds = weighInBounds(units: units)
        let low = units.displayedWeightNumber(bounds.low, maxFractionDigits: 0)
        let high = units.displayedWeightNumber(bounds.high, maxFractionDigits: 0)
        let name = PulseSpoken.weightUnitName(units: units)
        return String(localized: "Entre un poids entre \(low) et \(high) \(name).", bundle: .module)
    }

    /// « Poids en kilos », « Poids en livres »: the title of the weigh-in sheet.
    static func weighInHeader(units: PulseUnits) -> String {
        String(localized: "Poids en \(PulseSpoken.weightUnitName(units: units))", bundle: .module)
    }

    /// « Poids, en kilos », « Poids, en livres »: the weigh-in field and the chart axis.
    static func weightFieldLabel(units: PulseUnits) -> String {
        String(localized: "Poids, en \(PulseSpoken.weightUnitName(units: units))", bundle: .module)
    }

    // MARK: Settings

    /// The load increments: from 0.5 to 10 kg by 0.5 kg, from 1 to 25 lb by 0.5 lb.
    static func incrementRange(units: PulseUnits) -> ClosedRange<Double> {
        units.weightUnit == .kg ? 0.5...10 : 1...25
    }

    static func incrementStep(units: PulseUnits) -> Double { 0.5 }

    /// A bar's weight: from 2 to 40 kg by 0.5 kg, from 5 to 90 lb by one pound.
    static func barRange(units: PulseUnits) -> ClosedRange<Double> {
        units.weightUnit == .kg ? 2...40 : 5...90
    }

    static func barStep(units: PulseUnits) -> Double {
        units.weightUnit == .kg ? 0.5 : 1
    }

    /// The plates offered, in the displayed unit, from heaviest to lightest.
    static func plateChoices(units: PulseUnits) -> [Double] {
        units.weightUnit == .kg ? [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5] : [55, 45, 35, 25, 15, 10, 5, 2.5, 1.25]
    }

    /// The plates offered, in stored kilograms: a nearby available plate (within conversion rounding) keeps its stored value,
    /// so the chip recognizes it and removes it exactly.
    /// An available plate that is not in the list (set in the other unit, 25 kg ≈ 55.1 lb) is added to it, in its place, to
    /// stay visible and be removable.
    static func plateOptions(units: PulseUnits, available: [Double]) -> [(kilograms: Double, label: String)] {
        let listed = plateChoices(units: units).map { value in
            let converted = units.kilograms(displayed: value)
            return available.first { abs($0 - converted) < 0.000_5 } ?? converted
        }
        let extra = available.filter { stored in !listed.contains { abs($0 - stored) < 0.000_5 } }
        return (listed + extra).sorted(by: >).map { kilograms in
            // Two decimals even in pounds: the 1.25 lb plate is not rounded.
            (kilograms, PulseFormat.decimal(units.editableWeight(kilograms: kilograms), maxFractionDigits: 2))
        }
    }

    /// A value stored in kilograms, as a setting step shows it (one decimal in pounds).
    static func displayed(_ kilograms: Double, units: PulseUnits) -> Double {
        units.editableWeight(kilograms: kilograms)
    }

    /// « Disques disponibles (kg) », « Disques disponibles (lb) ».
    static func platesTitle(units: PulseUnits) -> String {
        String(localized: "Disques disponibles (\(units.weightSymbol))", bundle: .module)
    }

    /// « Garde au moins un disque et une barre de plus de 0 kilo. », « … de plus de 0 livre. »
    static func invalidPlatesMessage(units: PulseUnits) -> String {
        String(localized: "Garde au moins un disque et une barre de plus de \(PulseSpoken.displayedWeight(0, units: units)).",
               bundle: .module)
    }

    /// « Une phrase dite à chaque kilomètre : la distance, le temps et l'allure. » The announcements stay per kilometer, even in
    /// miles: times per kilometer are stored with the run.
    static var runAnnouncementsFooter: String {
        String(localized: "Une phrase dite à chaque kilomètre : la distance, le temps et l'allure.", bundle: .module)
    }
}
