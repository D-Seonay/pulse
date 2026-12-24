import PulseDesignSystem
import SwiftUI

/// The zone of the acute to chronic load ratio, at the bounds of the engine's `ACWRZone` (which widgets do not read):
/// under 0.8, up to 1.3, under 1.5, beyond.
public enum WidgetLoadZone: Sendable, Equatable {
    case undertraining
    case optimal
    case elevated
    case risk

    public init(ratio: Double) {
        if ratio < 0.8 {
            self = .undertraining
        } else if ratio <= 1.3 {
            self = .optimal
        } else if ratio < 1.5 {
            self = .elevated
        } else {
            self = .risk
        }
    }

    /// The zone in full words, as on the Today card.
    public var text: String {
        switch self {
        case .undertraining: String(localized: "Sous-entraînement", bundle: .module)
        case .optimal: String(localized: "Zone optimale", bundle: .module)
        case .elevated: String(localized: "Charge élevée", bundle: .module)
        case .risk: String(localized: "Risque de blessure", bundle: .module)
        }
    }

    public var isOptimal: Bool { self == .optimal }

    /// The color of the zone text, the one on the pill of the Load card on Today: ink for the optimal zone, gray for a high load,
    /// the only signal for injury risk, slate for undertraining.
    public var tint: Color {
        switch self {
        case .undertraining: PulsePalette.run
        case .optimal: PulsePalette.ok
        case .elevated: PulsePalette.warn
        case .risk: PulsePalette.bad
        }
    }
}
