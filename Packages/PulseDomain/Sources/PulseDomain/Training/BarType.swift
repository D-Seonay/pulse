import Foundation

/// Les barres du calculateur de disques (issue #153) : olympique, femme, EZ et trap bar. Leur poids se règle dans le profil.
public enum BarType: String, Sendable, Codable, CaseIterable {
    case olympic
    case women
    case ez
    case trap

    /// Le poids usuel de la barre, en kilos : 20, 15, 10 et 25.
    public var defaultWeightKg: Double {
        switch self {
        case .olympic: 20
        case .women: 15
        case .ez: 10
        case .trap: 25
        }
    }

    /// La barre que l'exercice laisse deviner : EZ pour le matériel « barre EZ » ou « EZ » dans le nom, trap bar pour « trap bar »,
    /// « hex bar » ou « barre hexagonale » dans le nom ; `nil` sinon (la barre olympique).
    public static func guess(equipment: Equipment?, name: String) -> BarType? {
        if equipment == .ezBar || name.range(of: #"(^|[^\p{L}])ez([^\p{L}]|$)"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return .ez
        }
        let trap = #"trap[\s_-]?bar|hex(agonale?)?[\s_-]?bar|barre hexagonale"#
        if name.range(of: trap, options: [.regularExpression, .caseInsensitive]) != nil { return .trap }
        return nil
    }

    /// La barre d'un exercice : le choix retenu pour lui, sinon celle que l'exercice laisse deviner, sinon l'olympique.
    public static func resolved(chosen: BarType?, equipment: Equipment?, name: String) -> BarType {
        chosen ?? guess(equipment: equipment, name: name) ?? .olympic
    }

    /// Vrai pour un exercice qui se charge en disques : à la barre, à la barre EZ, ou à la trap bar reconnue par son nom (un
    /// exercice perso classé « machine », par exemple).
    public static func usesBar(equipment: Equipment?, name: String) -> Bool {
        equipment == .barbell || equipment == .ezBar || guess(equipment: equipment, name: name) == .trap
    }
}
