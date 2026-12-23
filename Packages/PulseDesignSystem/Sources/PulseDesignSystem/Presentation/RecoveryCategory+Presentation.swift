import PulseDomain
import SwiftUI

/// The tone of a category: color never carries the information alone, the name is always written.
public enum CategoryTone: Sendable {
    case positive
    case caution
    case critical

    /// On the halftone slab, the `opalOK`… tints stay readable over the halftone.
    public func color(onOpal: Bool) -> Color {
        switch self {
        case .positive: onOpal ? PulsePalette.opalOK : PulsePalette.ok
        case .caution: onOpal ? PulsePalette.opalWarn : PulsePalette.warn
        case .critical: onOpal ? PulsePalette.opalBad : PulsePalette.bad
        }
    }
}

public extension RecoveryCategory {
    var localizedName: String {
        switch self {
        case .optimal: String(localized: "Forme optimale", bundle: .module)
        case .normal: String(localized: "Forme normale", bundle: .module)
        case .moderateFatigue: String(localized: "Fatigue modérée", bundle: .module)
        case .overreached: String(localized: "Surmenage", bundle: .module)
        }
    }

    var tone: CategoryTone {
        switch self {
        case .optimal, .normal: .positive
        case .moderateFatigue: .caution
        case .overreached: .critical
        }
    }
}
