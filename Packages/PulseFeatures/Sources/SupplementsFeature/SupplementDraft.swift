import Foundation
import PulseDomain
import PulseServices

/// A supplement's form (spec M5 §10), before saving. A suggestion prefills everything except the dose (and the ratio).
public struct SupplementDraft: Sendable, Equatable {
    public var name = ""
    public var form: SupplementForm = .capsule
    /// The fixed dose entered; for a weight-based dose, the last computed dose, kept when no weight is known.
    public var dose: Double?
    public var unit: DoseUnit = .mg
    /// « Dose selon mon poids » (#182): the dose comes from `ratio` × the weight, Pulse only does the math.
    public var perKg = false
    /// The per-kilo ratio entered by the user, in the supplement's unit (g/kg, mg/kg…). Never prefilled.
    public var ratio: Double?
    /// The ratio and unit that gave the saved dose of a weight-based supplement: without a weight, this dose only holds for them.
    var savedBasis: PerKgBasis?
    /// The unit without a ratio (doses), replaced while the dose is weight-based, put back when the dose is fixed again.
    var unitSwap: UnitSwap?

    /// A ratio and its unit.
    struct PerKgBasis: Sendable, Equatable {
        var ratio: Double
        var unit: DoseUnit
    }

    /// `previous` replaced by `replacement`: on a fixed dose, `previous` comes back if the unit is still `replacement`.
    struct UnitSwap: Sendable, Equatable {
        var previous: DoseUnit
        var replacement: DoseUnit
    }
    public var timing: SupplementTiming = .fixedTime
    /// The time of an intake at a fixed time or at bedtime, in minutes after midnight.
    public var minutes = 8 * 60
    /// « Suivre mes nuits » of a bedtime intake: the time comes from the Apple Health nights when there are enough, otherwise
    /// from `minutes`. Offered by default for a new bedtime supplement.
    public var followsNights = true
    public var days: SupplementDays = .everyDay
    public var weekdays: Set<Weekday> = []
    public var reminder = true
    public var healthType: SupplementHealthType?
    public var stock: Double?
    public var threshold: Double?
    /// The chosen suggestion, to highlight it in the chips.
    public var suggestionID: String?

    static let defaultBedtimeMinutes = 22 * 60 + 30

    public init() {}

    /// `followsNights`: this device's « Suivre mes nuits » setting for this supplement.
    public init(_ supplement: Supplement, followsNights: Bool = false) {
        name = supplement.name
        form = supplement.form
        dose = supplement.dose
        unit = supplement.unit
        if case .perKg(let ratio) = supplement.doseMode {
            perKg = true
            self.ratio = ratio
            savedBasis = PerKgBasis(ratio: ratio, unit: supplement.unit)
        }
        timing = supplement.timing
        minutes = supplement.timeOfDayMinutes ?? (supplement.timing == .bedtime ? Self.defaultBedtimeMinutes : 8 * 60)
        self.followsNights = supplement.timing == .bedtime && followsNights
        days = supplement.days
        weekdays = Set(supplement.customWeekdays)
        reminder = supplement.reminderEnabled
        healthType = supplement.healthType
        stock = supplement.stockDoses
        threshold = supplement.lowStockThreshold
    }

    /// Prefills from a suggestion; the dose and ratio entered stay, Pulse never proposes them. Under a weight-based dose, the
    /// ratio unit stays (3 mg/kg does not become 3 g/kg); a suggestion in doses turns them into a fixed dose.
    public mutating func apply(_ suggestion: SupplementSuggestion) {
        suggestionID = suggestion.id
        name = suggestion.name
        form = suggestion.form
        if !perKg {
            unit = suggestion.unit
        } else if SupplementDosePerKg.supports(suggestion.unit) {
            unitSwap = nil
        } else {
            unitSwap = UnitSwap(previous: suggestion.unit, replacement: unit)
        }
        timing = suggestion.timing
        if let time = suggestion.timeOfDayMinutes { minutes = time }
        days = suggestion.days
        healthType = suggestion.healthType
    }

    /// The timing changes: a bedtime time restarts at 22:30 and offers to follow the nights, a fixed time restarts at 8:00.
    public mutating func setTiming(_ timing: SupplementTiming) {
        guard timing != self.timing else { return }
        if timing == .bedtime && self.timing != .bedtime {
            minutes = Self.defaultBedtimeMinutes
            followsNights = true
        }
        if timing == .fixedTime && self.timing == .bedtime { minutes = 8 * 60 }
        self.timing = timing
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What is missing to save with this weight (the weight used for calculations, in kilograms); `nil` when the form is complete.
    public func problem(weightKg: Double?) -> String? {
        if trimmedName.isEmpty { return String(localized: "Donne un nom au complément.", bundle: .module) }
        if perKg {
            if let problem = perKgProblem(weightKg: weightKg) { return problem }
        } else {
            guard let dose, dose > 0 else { return String(localized: "Indique ta dose par prise.", bundle: .module) }
        }
        if days == .custom && weekdays.isEmpty { return String(localized: "Choisis au moins un jour.", bundle: .module) }
        return nil
    }

    var usesTime: Bool {
        timing == .fixedTime || timing == .bedtime
    }

    /// « Suivre mes nuits » as it will be saved: only for a bedtime intake.
    public var savesFollowingNights: Bool {
        timing == .bedtime && followsNights
    }

    /// The time picker is useful: fixed time, bedtime at a fixed time, or bedtime that follows nights still too few
    /// (`habitualBedtime` nil) and so keeps its time.
    func showsTimePicker(habitualBedtime: Int?) -> Bool {
        usesTime && !(savesFollowingNights && habitualBedtime != nil)
    }

    /// What will be written to Apple Health at each intake (the computed dose for a weight-based dose), or why nothing will be;
    /// `nil` without a type.
    public func healthNote(weightKg: Double?) -> String? {
        guard let healthType else { return nil }
        guard let dose = effectiveDose(weightKg: weightKg), dose > 0 else {
            return String(localized: "Chaque prise sera écrite dans Apple Santé.", bundle: .module)
        }
        guard let amount = SupplementHealthDose.amount(dose: dose, unit: unit, type: healthType) else {
            return String(localized: "Avec cette unité, Pulse ne peut pas écrire la quantité dans Apple Santé.", bundle: .module)
        }
        let unit: DoseUnit = switch healthType {
        case .vitaminD: .microgram
        case .magnesium, .caffeine: .mg
        case .protein: .gram
        }
        let quantity = SupplementText.dose(amount, unit: unit)
        return String(localized: "Écrit dans Apple Santé : \(quantity) par prise.", bundle: .module)
    }

    /// The saved supplement: `existing` keeps its identifier, order, creation and archiving. A weight-based dose keeps its
    /// ratio and the dose computed with `weightKg`, read back when no weight is known.
    public func supplement(existing: Supplement?, order: Int, now: Date, weightKg: Double? = nil) -> Supplement {
        Supplement(id: existing?.id ?? UUID(), name: trimmedName, form: form, dose: effectiveDose(weightKg: weightKg) ?? 0,
                   unit: unit, dosePerKg: perKg ? ratio : nil, timing: timing, timeOfDayMinutes: usesTime ? minutes : nil, days: days,
                   customWeekdays: days == .custom ? Weekday.allCases.filter(weekdays.contains) : [],
                   stockDoses: stock.map { max(0, $0) }, lowStockThreshold: stock == nil ? nil : threshold.map { max(0, $0) },
                   reminderEnabled: reminder, healthKitType: healthType?.rawValue, isArchived: existing?.isArchived ?? false,
                   order: existing?.order ?? order, createdAt: existing?.createdAt ?? now, updatedAt: now)
    }
}

// MARK: - Weight-based dose (#182)

extension SupplementDraft {
    /// The computed dose: the ratio × the weight, rounded; `nil` outside a weight-based dose, without a ratio, without a
    /// weight, or too small to be displayed.
    public func computedDose(weightKg: Double?) -> Double? {
        guard perKg, let ratio else { return nil }
        return SupplementDosePerKg.dose(ratio: ratio, weightKg: weightKg, unit: unit)
    }

    /// The last computed dose of a saved supplement, when no weight is known: only for the ratio and unit that gave it.
    public var fallbackDose: Double? {
        guard perKg, let ratio, let savedBasis, savedBasis == PerKgBasis(ratio: ratio, unit: unit), let dose, dose > 0 else {
            return nil
        }
        return dose
    }

    /// The dose that will be saved: the fixed dose, or the computed dose; without a weight, the last computed (`fallbackDose`).
    public func effectiveDose(weightKg: Double?) -> Double? {
        guard perKg else { return dose }
        return weightKg == nil ? fallbackDose : computedDose(weightKg: weightKg)
    }

    /// What prevents a weight-based dose: no ratio, a unit without a ratio, a dose too small to be displayed (with the smaller
    /// unit to take), or no weight, the last computed dose no longer holding for this ratio.
    public func perKgProblem(weightKg: Double?) -> String? {
        guard perKg else { return nil }
        guard let ratio, ratio > 0 else { return String(localized: "Indique ton ratio par kilo.", bundle: .module) }
        guard SupplementDosePerKg.supports(unit) else {
            return String(localized: "Choisis une unité de quantité pour une dose selon ton poids.", bundle: .module)
        }
        switch SupplementDosePerKg.calculate(ratio: ratio, weightKg: weightKg, unit: unit) {
        case .dose:
            return nil
        case .tooSmall(let smaller?):
            let current = SupplementLabels.unit(unit)
            let ratioUnit = SupplementLabels.ratioUnit(smaller)
            return String(localized: "Dose trop petite pour être arrondie en \(current) : indique ton ratio en \(ratioUnit).",
                          bundle: .module)
        case .tooSmall(nil):
            return String(localized: "Dose trop petite pour être arrondie : vérifie ton ratio.", bundle: .module)
        case .unavailable:
            if fallbackDose != nil { return nil }
            if savedBasis != nil {
                return String(localized: "Sans poids, Pulse ne peut pas recalculer ta dose : ajoute ton poids.", bundle: .module)
            }
            return String(localized: "Ajoute ton poids pour calculer ta dose.", bundle: .module)
        }
    }

    /// « 75 kg × 0,1 g/kg = 7,5 g », the calculation preview; `nil` without a ratio or without a weight.
    public func perKgPreview(weightKg: Double?, units: PulseUnits = .current) -> String? {
        guard perKg, let ratio else { return nil }
        return SupplementText.perKgPreview(ratio: ratio, unit: unit, weightKg: weightKg, units: units)
    }

    /// The units offered: all of them for a fixed dose, the quantity units for a weight-based dose.
    var availableUnits: [DoseUnit] {
        perKg ? DoseUnit.allCases.filter(SupplementDosePerKg.supports) : DoseUnit.allCases
    }

    /// Switches to a weight-based dose or to a fixed dose. In doses, the unit switches to gram (no « doses par kilo ») and goes
    /// back on a fixed dose if it has not changed meanwhile; otherwise, back on a fixed dose, the computed dose fills an empty field.
    public mutating func setPerKg(_ isOn: Bool, weightKg: Double?) {
        guard isOn != perKg else { return }
        if isOn {
            if !SupplementDosePerKg.supports(unit) {
                unitSwap = UnitSwap(previous: unit, replacement: .gram)
                unit = .gram
            }
        } else if let unitSwap, unit == unitSwap.replacement {
            unit = unitSwap.previous
        } else if dose == nil {
            dose = computedDose(weightKg: weightKg)
        }
        if !isOn { unitSwap = nil }
        perKg = isOn
    }
}
