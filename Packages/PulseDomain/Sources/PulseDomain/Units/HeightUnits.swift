import Foundation

/// L'unité de la taille saisie : centimètres, ou pieds et pouces dans une région au système de mesure américain ou britannique
/// (issue #195). La taille reste stockée en centimètres (`UserProfile.heightCm`).
public enum HeightUnit: String, Sendable, CaseIterable {
    case centimeters
    case feetAndInches
}

/// Une taille en pieds et pouces entiers : 5 pieds 11 pouces. Toujours normalisée : jamais négative, des pouces de 0 à 11.
public struct ImperialHeight: Sendable, Equatable {
    static let centimetersPerInch = 2.54
    static let inchesPerFoot = 12

    public let feet: Int
    public let inches: Int

    /// Des pouces au-delà de 11 sont reportés sur les pieds (0 pied 71 pouces : 5 pieds 11) ; un total négatif donne zéro.
    public init(feet: Int, inches: Int) {
        let total = max(0, feet * Self.inchesPerFoot + inches)
        self.feet = total / Self.inchesPerFoot
        self.inches = total % Self.inchesPerFoot
    }

    /// Des centimètres, au pouce le plus proche ; zéro pour une valeur négative ou non finie.
    public init(centimeters: Double) {
        let total = (centimeters / Self.centimetersPerInch).rounded()
        guard total.isFinite, total > 0, total < 10_000 else {
            self.init(feet: 0, inches: 0)
            return
        }
        self.init(feet: 0, inches: Int(total))
    }

    public var centimeters: Double {
        Double(feet * Self.inchesPerFoot + inches) * Self.centimetersPerInch
    }

    /// La taille à stocker après un choix de pieds et de pouces. Sans pieds, pas de taille. Les mêmes pieds et pouces que la
    /// taille déjà stockée la gardent telle quelle (178 cm lus dans Apple Santé restent 178, pas 177,8) ; sinon, le pouce entier,
    /// ramené dans la plage acceptée (`HeightLimits`) : « 3 pi » donne 3 pi 4 po, « 8 pi » au plus 8 pi 2 po. Sans cela, le
    /// premier choix de pieds serait refusé et les pouces resteraient inaccessibles.
    public static func centimeters(feet: Int?, inches: Int?, replacing stored: Double?) -> Double? {
        guard let feet else { return nil }
        let chosen = ImperialHeight(feet: feet, inches: inches ?? 0)
        if let stored, ImperialHeight(centimeters: stored) == chosen { return stored }
        let total = chosen.feet * inchesPerFoot + chosen.inches
        let range = HeightLimits.inches
        return Double(min(max(total, range.lowerBound), range.upperBound)) * centimetersPerInch
    }
}

/// Les tailles acceptées : de 100 à 250 cm, soit de 40 à 98 pouces entiers (3 pi 4 po à 8 pi 2 po).
public enum HeightLimits {
    public static let centimeters = 100.0...250.0
    /// Les pouces entiers dont la taille tombe dans `centimeters`.
    public static let inches: ClosedRange<Int> = {
        let low = Int((centimeters.lowerBound / ImperialHeight.centimetersPerInch).rounded(.up))
        let high = Int((centimeters.upperBound / ImperialHeight.centimetersPerInch).rounded(.down))
        return low...high
    }()
}

extension WeightUnit {
    /// L'unité de poids d'un nouveau profil d'après le système de mesure de la région : des livres aux États-Unis, des kilos
    /// ailleurs. Au Royaume-Uni aussi : les salles y chargent en kilos, même si les distances sont en miles et la taille en pieds.
    public static func regionDefault(for measurementSystem: Locale.MeasurementSystem) -> WeightUnit {
        measurementSystem == .us ? .lb : .kg
    }
}
