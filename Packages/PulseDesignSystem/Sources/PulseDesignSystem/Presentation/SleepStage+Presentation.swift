import PulseDomain
import SwiftUI

/// Le nom et la couleur d'une phase de sommeil, communs à l'écran Nuit et aux barres de Stats. Chaque couleur a deux tirages et
/// atteint 3:1 sur le fond et la carte de son apparence : sur le papier en clair, sur le noir en sombre ; les tranches voisines
/// d'une barre (profond, léger, paradoxal, sans phase) diffèrent aussi par leur clarté, pour un daltonisme courant. Le nom est
/// toujours écrit à côté.
public extension SleepStage {
    /// Les rangées de l'hypnogramme, de haut en bas.
    static let chartOrder: [SleepStage] = [.awake, .rem, .core, .deep]

    var displayName: String {
        switch self {
        case .deep: String(localized: "Profond", bundle: .module)
        case .core: String(localized: "Léger", bundle: .module)
        case .rem: String(localized: "Paradoxal", bundle: .module)
        case .awake: String(localized: "Éveil", bundle: .module)
        case .asleepUnspecified: String(localized: "Endormi", bundle: .module)
        case .inBed: String(localized: "Au lit", bundle: .module)
        }
    }

    /// Le tirage clair, sur le papier.
    var colorRGBA: PulseRGBA {
        switch self {
        case .deep: PulseRGBA(hex: 0x1E3A8A)
        case .core: PulseRGBA(hex: 0x3B82F6)
        case .rem: PulseRGBA(hex: 0x7C3AED)
        case .awake: PulseRGBA(hex: 0xC2410C)
        case .asleepUnspecified: PulseRGBA(hex: 0x44403C)
        case .inBed: PulseRGBA(hex: 0x68655F)
        }
    }

    /// Le tirage sombre : des teintes plus claires, lisibles sur le noir.
    var darkColorRGBA: PulseRGBA {
        switch self {
        case .deep: PulseRGBA(hex: 0x6070E8)
        case .core: PulseRGBA(hex: 0x93C5FD)
        case .rem: PulseRGBA(hex: 0x8B5CF6)
        case .awake: PulseRGBA(hex: 0xFB8C3C)
        case .asleepUnspecified: PulseRGBA(hex: 0xA8A29E)
        case .inBed: PulseRGBA(hex: 0x8C8983)
        }
    }

    var color: Color { Color(light: colorRGBA, dark: darkColorRGBA) }
}
