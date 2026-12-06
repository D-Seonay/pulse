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
    /// taille déjà stockée la gardent telle quelle (178 cm lus dans Apple Santé restent 178, pas 177,8) ; sinon, le pouce entier.
    public static func centimeters(feet: Int?, inches: Int?, replacing stored: Double?) -> Double? {
        guard let feet else { return nil }
        let chosen = ImperialHeight(feet: feet, inches: inches ?? 0)
        if let stored, ImperialHeight(centimeters: stored) == chosen { return stored }
        return chosen.centimeters
    }
}

extension WeightUnit {
    /// L'unité de poids d'un nouveau profil d'après le système de mesure de la région : des livres aux États-Unis, des kilos
    /// ailleurs. Au Royaume-Uni aussi : les salles y chargent en kilos, même si les distances sont en miles et la taille en pieds.
    public static func regionDefault(for measurementSystem: Locale.MeasurementSystem) -> WeightUnit {
        measurementSystem == .us ? .lb : .kg
    }
}
