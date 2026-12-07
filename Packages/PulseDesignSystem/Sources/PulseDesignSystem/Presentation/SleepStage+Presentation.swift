import PulseDomain
import SwiftUI

/// Le nom et le motif d'une phase de sommeil, communs à l'écran Nuit et aux barres de Stats. Aucune couleur : chaque phase a
/// son motif à l'encre (`InkPattern`), lisible en clair comme en sombre et avec un daltonisme. Le nom est toujours écrit à côté.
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

    /// Le motif à l'encre de la phase, le même dans l'hypnogramme, la répartition d'une nuit et les barres de Stats : profond
    /// plein, léger en trame de points, paradoxal en hachures, éveil en contour vide ; le temps sans phase, à l'encre pâle.
    var inkPattern: InkPattern {
        switch self {
        case .deep: .solid
        case .core: .dots
        case .rem: .hatch
        case .awake: .outline
        case .asleepUnspecified, .inBed: .faded
        }
    }
}
