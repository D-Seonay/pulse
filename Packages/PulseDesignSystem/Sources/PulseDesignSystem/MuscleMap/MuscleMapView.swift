import PulseDomain
import SwiftUI

/// La carte musculaire : face et dos côte à côte, dans la silhouette de `muscleMapFigure`. Corps en `muscleBody`, régions
/// de base éteintes en `muscleOff`, niveaux 1 à 4 en mélange accent / `muscleOff`. Les régions en surimpression ne sont
/// dessinées que si elles sont allumées.
/// Avec `pulseMonochrome` (widget teinté, transparent, en veille), où ces aplats se confondraient, tout s'écrit à l'encre du
/// premier plan et seule l'opacité distingue le corps, les régions éteintes et les niveaux (`monochromeOpacity`).
/// `label` est lu par VoiceOver à la place du dessin : les appelants passent `MuscleMapSummary.text`, qui donne les niveaux.
public struct MuscleMapView: View {
    private let levels: [MuscleMapRegion: Int]
    private let label: String
    private let height: CGFloat
    private let artwork = MuscleMapArtwork.bundled

    @Environment(\.pulseTheme) private var theme
    @Environment(\.muscleMapFigure) private var figure
    @Environment(\.pulseMonochrome) private var isMonochrome

    public init(levels: [MuscleMapRegion: Int], label: String, height: CGFloat) {
        self.levels = levels
        self.label = label
        self.height = height
    }

    public var body: some View {
        HStack(spacing: height * 0.08) {
            silhouette(.front)
            silhouette(.back)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }

    private func silhouette(_ side: MuscleMapSide) -> some View {
        let box = artwork.viewBox(side, figure: figure)
        let accent = PulsePalette.accent(for: theme).accent
        return Canvas { context, size in
            draw(side, accent: accent, in: &context, size: size)
        }
        .aspectRatio(box.width / max(box.height, 1), contentMode: .fit)
        .frame(height: height)
    }

    private func draw(_ side: MuscleMapSide, accent: PulseTone, in context: inout GraphicsContext, size: CGSize) {
        let box = artwork.viewBox(side, figure: figure)
        guard box.width > 0, box.height > 0 else { return }
        let transform = Self.transform(for: box, in: size)

        for layer in artwork.layers(side, figure: figure) {
            if isMonochrome {
                guard let opacity = Self.monochromeOpacity(for: layer.region, levels: levels) else { continue }
                var ink = context
                ink.opacity = opacity
                for path in layer.paths {
                    ink.fill(path.applying(transform), with: .foreground)
                }
                continue
            }
            guard let color = fill(for: layer.region, accent: accent) else { continue }
            for path in layer.paths {
                context.fill(path.applying(transform), with: .color(color))
            }
        }
    }

    /// L'opacité d'une couche en monochrome : le corps à peine marqué, une région éteinte un peu plus, une région allumée à la
    /// part d'accent de son niveau (`MuscleIntensity.accentShares`) ; une région en surimpression éteinte : rien.
    nonisolated static func monochromeOpacity(for region: MuscleMapRegion?, levels: [MuscleMapRegion: Int]) -> Double? {
        guard let region else { return 0.14 }
        let level = levels[region] ?? 0
        if level > 0 {
            let shares = MuscleIntensity.accentShares
            return shares[min(level, shares.count) - 1]
        }
        return region.isOverlay ? nil : 0.3
    }

    /// Ramène la `viewBox` sur la toile : d'abord le décalage de son origine, puis l'échelle.
    static func transform(for box: CGRect, in size: CGSize) -> CGAffineTransform {
        let scale = min(size.width / box.width, size.height / box.height)
        // `translatedBy` s'applique avant l'échelle : le point devient `(p − origine) × échelle`.
        return CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -box.minX, y: -box.minY)
    }

    /// Le corps en `muscleBody`, une région allumée à son niveau, une région de base éteinte en `muscleOff`,
    /// une région en surimpression éteinte : rien.
    private func fill(for region: MuscleMapRegion?, accent: PulseTone) -> Color? {
        guard let region else { return PulsePalette.muscleBody }
        let level = levels[region] ?? 0
        if level > 0 { return MuscleIntensity.color(level: level, accent: accent) }
        return region.isOverlay ? nil : PulsePalette.muscleOff
    }
}

#Preview("Séance Push") {
    MuscleMapView(
        levels: [.chest: 4, .triceps: 3, .frontDeltoid: 2],
        label: MuscleMapSummary.text(levels: [.chest: .maximum, .triceps: .strong, .frontDelts: .moderate]),
        height: 320
    )
    .padding()
    .background(PulsePalette.background)
}

#Preview("Silhouette d'homme") {
    MuscleMapView(
        levels: [.chest: 4, .triceps: 3, .frontDeltoid: 2],
        label: MuscleMapSummary.text(levels: [.chest: .maximum, .triceps: .strong, .frontDelts: .moderate]),
        height: 320
    )
    .environment(\.muscleMapFigure, .male)
    .padding()
    .background(PulsePalette.background)
}

#Preview("Accessibilité 3") {
    MuscleMapView(
        levels: [.chest: 4, .triceps: 3, .frontDeltoid: 2],
        label: MuscleMapSummary.text(levels: [.chest: .maximum, .triceps: .strong, .frontDelts: .moderate]),
        height: 200
    )
    .padding()
    .background(PulsePalette.background)
    .dynamicTypeSize(.accessibility3)
}
