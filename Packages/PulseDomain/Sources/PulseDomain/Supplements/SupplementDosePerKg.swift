import Foundation

/// Comment se trouve la dose d'une prise (#182) : la dose saisie, ou le ratio de l'utilisateur multiplié par son poids. Pulse ne
/// propose jamais de ratio : il vient de la notice du produit ou d'un professionnel de santé, Pulse ne fait que le calcul.
public enum SupplementDoseMode: Sendable, Equatable {
    case fixed
    /// Un ratio par kilo de poids corporel, dans l'unité du complément (g/kg, mg/kg…).
    case perKg(ratio: Double)
}

/// Le résultat d'un calcul de dose selon le poids.
public enum SupplementDosePerKgResult: Sendable, Equatable {
    /// La dose arrondie.
    case dose(Double)
    /// La dose tombe sous le plus petit pas affichable : elle n'est pas remontée. `smallerUnit` est l'unité où elle se lirait
    /// (le mg pour le g, le µg pour le mg) ; `nil` sans unité plus petite.
    case tooSmall(smallerUnit: DoseUnit?)
    /// Pas de calcul : pas de poids, pas de ratio positif, ou une unité sans ratio (les doses).
    case unavailable
}

/// Le calcul d'une dose selon le poids : ratio × poids (arrondi au dixième de kilo), puis un arrondi lisible relatif à la dose.
public enum SupplementDosePerKg {
    /// Le pas d'arrondi ne dépasse pas 5 % de la dose : l'arrondi la déplace de 2,5 % au plus.
    public static let maximumRelativeStep = 0.05
    /// Le plus petit pas affichable : les doses s'affichent avec deux décimales au plus.
    public static let smallestStep = 0.01

    /// Les pas lisibles, du plus petit au plus grand : 0,01, 0,02, 0,05, 0,1, 0,25, 0,5, puis 1, 2,5 et 5 × 10ⁿ.
    static let steps: [Double] = [0.01, 0.02, 0.05, 0.1, 0.25, 0.5]
        + (0...9).flatMap { power in [1.0, 2.5, 5].map { $0 * pow(10, Double(power)) } }

    /// Le ratio se donne par kilo dans une unité de quantité ; « des doses par kilo » n'a pas de sens.
    public static func supports(_ unit: DoseUnit) -> Bool {
        unit != .serving
    }

    /// L'unité où une dose trop petite se lirait : le mg pour le g, le µg pour le mg ; `nil` sans unité plus petite.
    public static func smallerUnit(than unit: DoseUnit) -> DoseUnit? {
        switch unit {
        case .gram: .mg
        case .mg: .microgram
        case .microgram, .iu, .ml, .serving: nil
        }
    }

    /// Le poids du calcul, celui que montre l'aperçu : arrondi au dixième de kilo.
    public static func calculationWeight(_ weightKg: Double) -> Double {
        (weightKg * 10).rounded() / 10
    }

    /// Ratio × poids, sans arrondi lisible (au milliardième, pour effacer le bruit des décimales binaires) ; `nil` sans poids ou
    /// ratio positif et fini.
    public static func rawDose(ratio: Double, weightKg: Double?) -> Double? {
        guard ratio.isFinite, ratio > 0, let weightKg, weightKg.isFinite, weightKg > 0 else { return nil }
        let raw = ratio * calculationWeight(weightKg)
        return (raw * 1_000_000_000).rounded() / 1_000_000_000
    }

    /// Le calcul complet : la dose arrondie, une dose trop petite pour être affichée, ou pas de calcul.
    public static func calculate(ratio: Double, weightKg: Double?, unit: DoseUnit) -> SupplementDosePerKgResult {
        guard supports(unit), let raw = rawDose(ratio: ratio, weightKg: weightKg), raw > 0 else { return .unavailable }
        guard let dose = rounded(raw) else { return .tooSmall(smallerUnit: smallerUnit(than: unit)) }
        return .dose(dose)
    }

    /// La dose d'une prise : ratio × poids, arrondie ; `nil` sans poids, sans ratio, en doses, ou trop petite pour être affichée.
    public static func dose(ratio: Double, weightKg: Double?, unit: DoseUnit) -> Double? {
        guard case .dose(let dose) = calculate(ratio: ratio, weightKg: weightKg, unit: unit) else { return nil }
        return dose
    }

    /// Une dose arrondie au pas lisible qui suit sa grandeur (`step(for:)`), au plus proche ; `nil` quand aucun pas affichable ne
    /// tient sous 5 % de la valeur (sous 0,2) : la dose n'est jamais remontée.
    public static func rounded(_ value: Double) -> Double? {
        guard value.isFinite, value > 0, let step = step(for: value) else { return nil }
        if step < 1 {
            // Multiplier par l'inverse entier du pas : 0,35 × 100 tombe juste, 0,35 ÷ 0,01 non.
            let perUnit = (1 / step).rounded()
            return (value * perUnit).rounded(.toNearestOrAwayFromZero) / perUnit
        }
        return (value / step).rounded(.toNearestOrAwayFromZero) * step
    }

    /// Le plus grand pas lisible sous 5 % de la valeur ; `nil` si même le plus petit pas affichable le dépasse.
    public static func step(for value: Double) -> Double? {
        let limit = value * maximumRelativeStep
        return steps.last { $0 <= limit + 1e-12 }
    }
}

extension Supplement {
    /// Le mode de dose : un ratio positif fait une dose selon le poids, sinon la dose est fixe.
    public var doseMode: SupplementDoseMode {
        get {
            guard let dosePerKg, dosePerKg.isFinite, dosePerKg > 0 else { return .fixed }
            return .perKg(ratio: dosePerKg)
        }
        set {
            switch newValue {
            case .fixed: dosePerKg = nil
            case .perKg(let ratio): dosePerKg = ratio
            }
        }
    }

    /// La dose d'une prise pour ce poids : la dose fixe, ou le ratio × le poids. Sans poids (ou en doses, ou pour une dose trop
    /// petite pour être affichée), la dernière dose enregistrée, celle calculée quand le complément a été enregistré.
    public func dose(weightKg: Double?) -> Double {
        guard case .perKg(let ratio) = doseMode,
              let computed = SupplementDosePerKg.dose(ratio: ratio, weightKg: weightKg, unit: unit) else { return dose }
        return computed
    }

    /// Le complément avec la dose de ce poids : ce que lisent l'écran, les rappels et la prise.
    public func resolvingDose(weightKg: Double?) -> Supplement {
        var resolved = self
        resolved.dose = dose(weightKg: weightKg)
        return resolved
    }
}
