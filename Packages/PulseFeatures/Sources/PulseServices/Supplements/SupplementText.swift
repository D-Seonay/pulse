import Foundation
import PulseDomain

/// Supplement texts: dose, time, moment. `PulseFormat` (design system) is not reachable from here: numbers are formatted in
/// place in the app locale, times by `PulseClock`.
public enum SupplementText {
    private static var appLocale: Locale { PulseLocale.current }

    /// 1 000; 2.5; 5: French style, without « ,0 ».
    public static func number(_ value: Double) -> String {
        value.formatted(.number.locale(appLocale).precision(.fractionLength(0...2)))
    }

    /// « 5 g », « 1 000 UI », « 25 µg », « 2 doses ».
    public static func dose(_ dose: Double, unit: DoseUnit) -> String {
        let value = number(dose)
        return switch unit {
        case .gram: String(localized: "\(value) g", bundle: .module)
        case .mg: String(localized: "\(value) mg", bundle: .module)
        case .microgram: String(localized: "\(value) µg", bundle: .module)
        case .iu: String(localized: "\(value) UI", bundle: .module)
        case .ml: String(localized: "\(value) ml", bundle: .module)
        case .serving where dose == 1: String(localized: "1 dose", bundle: .module)
        case .serving: String(localized: "\(value) doses", bundle: .module)
        }
    }

    public static func dose(of supplement: Supplement) -> String {
        dose(supplement.dose, unit: supplement.unit)
    }

    /// « 0,1 », « 0,0005 », « 1,23 », « 40 »: a ratio with at least three significant digits, no extra zero and no thousands
    /// separator. A small ratio never shows as « 0 ».
    public static func ratioNumber(_ ratio: Double) -> String {
        guard ratio.isFinite, ratio > 0 else { return number(ratio) }
        let decimals = min(max(0, 2 - Int(log10(ratio).rounded(.down))), 9)
        return ratio.formatted(.number.locale(appLocale).precision(.fractionLength(0...decimals)).grouping(.never))
    }

    /// « 0,1 g/kg », « 3 mg/kg », « 40 UI/kg »: the ratio of a weight-based dose (#182).
    public static func ratio(_ ratio: Double, unit: DoseUnit) -> String {
        let value = ratioNumber(ratio)
        return switch unit {
        case .gram: String(localized: "\(value) g/kg", bundle: .module)
        case .mg: String(localized: "\(value) mg/kg", bundle: .module)
        case .microgram: String(localized: "\(value) µg/kg", bundle: .module)
        case .iu: String(localized: "\(value) UI/kg", bundle: .module)
        case .ml: String(localized: "\(value) ml/kg", bundle: .module)
        case .serving: "\(value)/kg"
        }
    }

    /// « 75 kg × 0,1 g/kg = 7,5 g »: the calculation of a weight-based dose, with the weight used (to the tenth of a kilogram).
    /// In pounds, the ratio stays per kilogram and the weight read (in pounds) is followed by the kilograms used:
    /// « 165 lb (74,8 kg) × 0,1 g/kg = 7,5 g ». `nil` with no weight, no ratio, or in doses.
    public static func perKgPreview(ratio: Double, unit: DoseUnit, weightKg: Double?, units: PulseUnits) -> String? {
        guard let weightKg, let dose = SupplementDosePerKg.dose(ratio: ratio, weightKg: weightKg, unit: unit) else { return nil }
        let kilograms = SupplementDosePerKg.calculationWeight(weightKg)
        let kilogramText = "\(kilograms.formatted(.number.locale(appLocale).precision(.fractionLength(0...1)))) kg"
        let weight = units.weightUnit == .kg ? kilogramText : "\(units.weight(weightKg, maxFractionDigits: 1)) (\(kilogramText))"
        return "\(weight) × \(Self.ratio(ratio, unit: unit)) = \(Self.dose(dose, unit: unit))"
    }

    /// 480 → « 8:00 » in French, « 8:00 AM » in the United States: the region's time outside French (#268).
    public static func time(minutes: Int, locale: Locale = PulseLocale.current) -> String {
        let clamped = min(max(0, minutes), 24 * 60 - 1)
        return PulseClock.text(minutes: clamped, locale: locale, padsFrenchHour: false)
    }

    /// The short label of an intake moment: « Heure fixe », « Avant la séance »...
    public static func timing(_ timing: SupplementTiming) -> String {
        switch timing {
        case .fixedTime: String(localized: "Heure fixe", bundle: .module)
        case .beforeWorkout: String(localized: "Avant la séance", bundle: .module)
        case .afterWorkout: String(localized: "Après la séance", bundle: .module)
        case .bedtime: String(localized: "Au coucher", bundle: .module)
        }
    }

    /// The title of a moment of the day.
    public static func moment(_ moment: SupplementMoment) -> String {
        switch moment {
        case .morning: String(localized: "Matin", bundle: .module)
        case .afternoon: String(localized: "Après-midi", bundle: .module)
        case .workout: String(localized: "Autour de la séance", bundle: .module)
        case .evening: String(localized: "Soir", bundle: .module)
        }
    }

    /// « 8:00 », « 17:30 · 30 min avant la séance », « Après la séance », « 22:30 · au coucher ».
    public static func planned(_ item: SupplementDueItem) -> String {
        let time = time(minutes: item.plannedMinutes)
        switch item.supplement.timing {
        case .fixedTime: return time
        case .beforeWorkout: return String(localized: "\(time) · 30 min avant la séance", bundle: .module)
        case .afterWorkout:
            return item.isWorkoutFinished ? String(localized: "\(time) · après la séance", bundle: .module)
                : String(localized: "Après la séance", bundle: .module)
        case .bedtime: return String(localized: "\(time) · au coucher", bundle: .module)
        }
    }

    /// The reminder body: « 1 000 UI · c'est l'heure de ta prise ».
    public static func reminderBody(_ supplement: Supplement) -> String {
        String(localized: "\(dose(of: supplement)) · c'est l'heure de ta prise", bundle: .module)
    }
}
