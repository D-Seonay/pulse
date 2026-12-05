import Foundation

/// Comment se trouve la dose d'une prise (#182) : la dose saisie, ou le ratio de l'utilisateur multiplié par son poids. Pulse ne
/// propose jamais de ratio : il vient de la notice du produit ou d'un professionnel de santé, Pulse ne fait que le calcul.
public enum SupplementDoseMode: Sendable, Equatable {
    case fixed
    /// Un ratio par kilo de poids corporel, dans l'unité du complément (g/kg, mg/kg…).
    case perKg(ratio: Double)
}

/// Le calcul d'une dose selon le poids : ratio × poids (arrondi au dixième de kilo), puis un arrondi lisible selon l'unité.
public enum SupplementDosePerKg {
    /// Le ratio se donne par kilo dans une unité de quantité ; « des doses par kilo » n'a pas de sens.
    public static func supports(_ unit: DoseUnit) -> Bool {
        unit != .serving
    }

    /// Le poids du calcul, celui que montre l'aperçu : arrondi au dixième de kilo.
    public static func calculationWeight(_ weightKg: Double) -> Double {
        (weightKg * 10).rounded() / 10
    }

    /// Ratio × poids, sans arrondi lisible (au millionième, pour effacer le bruit des décimales binaires) ; `nil` sans poids ou
    /// ratio positif et fini.
    public static func rawDose(ratio: Double, weightKg: Double?) -> Double? {
        guard ratio.isFinite, ratio > 0, let weightKg, weightKg.isFinite, weightKg > 0 else { return nil }
        let raw = ratio * calculationWeight(weightKg)
        return (raw * 1_000_000).rounded() / 1_000_000
    }

    /// La dose d'une prise : ratio × poids, arrondie selon l'unité ; `nil` sans poids, sans ratio, ou en doses.
    public static func dose(ratio: Double, weightKg: Double?, unit: DoseUnit) -> Double? {
        guard supports(unit), let raw = rawDose(ratio: ratio, weightKg: weightKg) else { return nil }
        return rounded(raw, unit: unit)
    }

    /// Une dose arrondie au pas de son unité et de sa grandeur (`step(for:unit:)`), au plus proche ; jamais à zéro : une dose
    /// positive trop petite pour le pas garde le plus petit pas.
    public static func rounded(_ value: Double, unit: DoseUnit) -> Double {
        guard value.isFinite, value > 0 else { return 0 }
        let step = step(for: value, unit: unit)
        let result: Double
        if step < 1 {
            // Multiplier par l'inverse entier du pas : 0,35 × 10 tombe juste, 0,35 ÷ 0,1 non.
            let perUnit = (1 / step).rounded()
            result = (value * perUnit).rounded(.toNearestOrAwayFromZero) / perUnit
        } else {
            result = (value / step).rounded(.toNearestOrAwayFromZero) * step
        }
        return result > 0 ? result : smallestStep(of: unit)
    }

    /// Le pas d'arrondi : au dixième sous 1 g ou 1 ml, au demi jusqu'à 10, puis à l'unité ; en mg et µg, au dixième sous 1, au
    /// demi jusqu'à 10, à l'unité jusqu'à 100, puis à la dizaine ; en UI, à l'unité jusqu'à 100, à la dizaine jusqu'à 1 000,
    /// puis par 50.
    public static func step(for value: Double, unit: DoseUnit) -> Double {
        switch unit {
        case .gram, .ml, .serving:
            value < 1 ? 0.1 : value < 10 ? 0.5 : 1
        case .mg, .microgram:
            value < 1 ? 0.1 : value < 10 ? 0.5 : value < 100 ? 1 : 10
        case .iu:
            value < 100 ? 1 : value < 1_000 ? 10 : 50
        }
    }

    private static func smallestStep(of unit: DoseUnit) -> Double {
        step(for: 0, unit: unit)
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

    /// La dose d'une prise pour ce poids : la dose fixe, ou le ratio × le poids. Sans poids (ou en doses), la dernière dose
    /// enregistrée, celle calculée quand le complément a été enregistré.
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
