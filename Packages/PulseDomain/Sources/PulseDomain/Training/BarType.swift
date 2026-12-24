import Foundation

/// The bars of the plate calculator (issue #153): Olympic, women's, EZ and trap bar. Their weight is set in the profile.
public enum BarType: String, Sendable, Codable, CaseIterable {
    case olympic
    case women
    case ez
    case trap

    /// The usual weight of the bar, in kilos: 20, 15, 10 and 25.
    public var defaultWeightKg: Double {
        switch self {
        case .olympic: 20
        case .women: 15
        case .ez: 10
        case .trap: 25
        }
    }

    /// The bar the exercise lets you guess: EZ for « barre EZ » equipment or « EZ » in the name, trap bar for « trap bar »,
    /// « hex bar » or « barre hexagonale » in the name; `nil` otherwise (the Olympic bar).
    public static func guess(equipment: Equipment?, name: String) -> BarType? {
        if equipment == .ezBar || name.range(of: #"(^|[^\p{L}])ez([^\p{L}]|$)"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return .ez
        }
        let trap = #"trap[\s_-]?bar|hex(agonale?)?[\s_-]?bar|barre hexagonale"#
        if name.range(of: trap, options: [.regularExpression, .caseInsensitive]) != nil { return .trap }
        return nil
    }

    /// The bar of an exercise: the choice kept for it, otherwise the one the exercise lets you guess, otherwise the Olympic.
    public static func resolved(chosen: BarType?, equipment: Equipment?, name: String) -> BarType {
        chosen ?? guess(equipment: equipment, name: name) ?? .olympic
    }

    /// True for an exercise loaded with plates: barbell, EZ bar, or trap bar recognized by its name (a custom exercise classed
    /// « machine », for example).
    public static func usesBar(equipment: Equipment?, name: String) -> Bool {
        equipment == .barbell || equipment == .ezBar || guess(equipment: equipment, name: name) == .trap
    }
}
