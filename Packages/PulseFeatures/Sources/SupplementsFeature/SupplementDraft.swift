import Foundation
import PulseDomain
import PulseServices

/// Le formulaire d'un complément (spec M5 §10), avant enregistrement. Une suggestion préremplit tout sauf la dose (et le ratio).
public struct SupplementDraft: Sendable, Equatable {
    public var name = ""
    public var form: SupplementForm = .capsule
    /// La dose fixe saisie ; pour une dose selon le poids, la dernière dose calculée, gardée quand aucun poids n'est connu.
    public var dose: Double?
    public var unit: DoseUnit = .mg
    /// « Dose selon mon poids » (#182) : la dose vient de `ratio` × le poids, Pulse ne fait que le calcul.
    public var perKg = false
    /// Le ratio par kilo saisi par l'utilisateur, dans l'unité du complément (g/kg, mg/kg…). Jamais prérempli.
    public var ratio: Double?
    /// Le ratio et l'unité qui ont donné la dose enregistrée d'un complément selon le poids : sans poids, cette dose ne vaut
    /// que pour eux.
    var savedBasis: PerKgBasis?
    /// L'unité sans ratio (les doses) remplacée le temps de la dose selon le poids, remise en dose fixe.
    var unitSwap: UnitSwap?

    /// Un ratio et son unité.
    struct PerKgBasis: Sendable, Equatable {
        var ratio: Double
        var unit: DoseUnit
    }

    /// `previous` remplacée par `replacement` : en dose fixe, `previous` revient si l'unité est toujours `replacement`.
    struct UnitSwap: Sendable, Equatable {
        var previous: DoseUnit
        var replacement: DoseUnit
    }
    public var timing: SupplementTiming = .fixedTime
    /// L'heure d'une prise à heure fixe ou au coucher, en minutes après minuit.
    public var minutes = 8 * 60
    /// « Suivre mes nuits » d'une prise au coucher : l'heure vient des nuits d'Apple Santé quand il y en a assez, sinon de
    /// `minutes`. Proposé par défaut pour un nouveau complément au coucher.
    public var followsNights = true
    public var days: SupplementDays = .everyDay
    public var weekdays: Set<Weekday> = []
    public var reminder = true
    public var healthType: SupplementHealthType?
    public var stock: Double?
    public var threshold: Double?
    /// La suggestion choisie, pour la mettre en avant dans les pastilles.
    public var suggestionID: String?

    static let defaultBedtimeMinutes = 22 * 60 + 30

    public init() {}

    /// `followsNights` : le réglage « Suivre mes nuits » de cet appareil pour ce complément.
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

    /// Préremplit depuis une suggestion ; la dose et le ratio saisis restent, Pulse n'en propose jamais. Sous une dose selon le
    /// poids, l'unité du ratio reste (3 mg/kg ne devient pas 3 g/kg) ; une suggestion en doses les rend en dose fixe.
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

    /// Le moment change : l'heure d'un coucher repart de 22:30 et propose de suivre les nuits, celle d'une heure fixe de 8:00.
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

    /// Ce qui manque pour enregistrer avec ce poids (le poids des calculs, en kilos) ; `nil` quand le formulaire est complet.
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

    /// « Suivre mes nuits » tel qu'il sera enregistré : seulement pour une prise au coucher.
    public var savesFollowingNights: Bool {
        timing == .bedtime && followsNights
    }

    /// Le sélecteur d'heure est utile : heure fixe, coucher à heure fixe, ou coucher qui suit des nuits encore trop rares
    /// (`habitualBedtime` nul) et garde donc son heure.
    func showsTimePicker(habitualBedtime: Int?) -> Bool {
        usesTime && !(savesFollowingNights && habitualBedtime != nil)
    }

    /// Ce qui sera écrit dans Apple Santé à chaque prise (la dose calculée pour une dose selon le poids), ou pourquoi rien ne
    /// le sera ; `nil` sans type.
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

    /// Le complément enregistré : `existing` garde son identifiant, son ordre, sa création et son archivage. Une dose selon le
    /// poids garde son ratio et la dose calculée avec `weightKg`, relue quand aucun poids n'est connu.
    public func supplement(existing: Supplement?, order: Int, now: Date, weightKg: Double? = nil) -> Supplement {
        Supplement(id: existing?.id ?? UUID(), name: trimmedName, form: form, dose: effectiveDose(weightKg: weightKg) ?? 0,
                   unit: unit, dosePerKg: perKg ? ratio : nil, timing: timing, timeOfDayMinutes: usesTime ? minutes : nil, days: days,
                   customWeekdays: days == .custom ? Weekday.allCases.filter(weekdays.contains) : [],
                   stockDoses: stock.map { max(0, $0) }, lowStockThreshold: stock == nil ? nil : threshold.map { max(0, $0) },
                   reminderEnabled: reminder, healthKitType: healthType?.rawValue, isArchived: existing?.isArchived ?? false,
                   order: existing?.order ?? order, createdAt: existing?.createdAt ?? now, updatedAt: now)
    }
}

// MARK: - Dose selon le poids (#182)

extension SupplementDraft {
    /// La dose calculée : le ratio × le poids, arrondie ; `nil` hors dose selon le poids, sans ratio, sans poids, ou trop petite
    /// pour être affichée.
    public func computedDose(weightKg: Double?) -> Double? {
        guard perKg, let ratio else { return nil }
        return SupplementDosePerKg.dose(ratio: ratio, weightKg: weightKg, unit: unit)
    }

    /// La dernière dose calculée d'un complément enregistré, quand aucun poids n'est connu : seulement pour le ratio et l'unité
    /// qui l'ont donnée.
    public var fallbackDose: Double? {
        guard perKg, let ratio, let savedBasis, savedBasis == PerKgBasis(ratio: ratio, unit: unit), let dose, dose > 0 else {
            return nil
        }
        return dose
    }

    /// La dose qui sera enregistrée : la dose fixe, ou la dose calculée ; sans poids, la dernière calculée (`fallbackDose`).
    public func effectiveDose(weightKg: Double?) -> Double? {
        guard perKg else { return dose }
        return weightKg == nil ? fallbackDose : computedDose(weightKg: weightKg)
    }

    /// Ce qui empêche une dose selon le poids : pas de ratio, une unité sans ratio, une dose trop petite pour être affichée
    /// (avec l'unité plus petite à prendre), ou pas de poids, la dernière dose calculée ne valant plus pour ce ratio.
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

    /// « 75 kg × 0,1 g/kg = 7,5 g », l'aperçu du calcul ; `nil` sans ratio ou sans poids.
    public func perKgPreview(weightKg: Double?, units: PulseUnits = .current) -> String? {
        guard perKg, let ratio else { return nil }
        return SupplementText.perKgPreview(ratio: ratio, unit: unit, weightKg: weightKg, units: units)
    }

    /// Les unités proposées : toutes pour une dose fixe, les unités de quantité pour une dose selon le poids.
    var availableUnits: [DoseUnit] {
        perKg ? DoseUnit.allCases.filter(SupplementDosePerKg.supports) : DoseUnit.allCases
    }

    /// Passe en dose selon le poids ou en dose fixe. En doses, l'unité passe au gramme (pas de « doses par kilo ») et revient
    /// en dose fixe si elle n'a pas changé entre-temps ; sinon, revenue en dose fixe, la dose calculée remplit un champ vide.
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
