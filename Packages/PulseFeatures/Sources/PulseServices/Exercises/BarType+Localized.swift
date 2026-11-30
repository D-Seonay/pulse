import Foundation
import PulseDomain

extension BarType {
    /// « Olympique », « Femme », « EZ », « Trap bar ».
    public var localizedName: String {
        switch self {
        case .olympic: String(localized: "Olympique", bundle: .module)
        case .women: String(localized: "Femme", bundle: .module)
        case .ez: String(localized: "EZ", bundle: .module)
        case .trap: String(localized: "Trap bar", bundle: .module)
        }
    }

    /// « barre olympique », « barre femme », « barre EZ », « trap bar » : la barre dans une phrase.
    public var spokenName: String {
        switch self {
        case .olympic: String(localized: "barre olympique", bundle: .module)
        case .women: String(localized: "barre femme", bundle: .module)
        case .ez: String(localized: "barre EZ", bundle: .module)
        case .trap: String(localized: "trap bar", bundle: .module)
        }
    }
}
