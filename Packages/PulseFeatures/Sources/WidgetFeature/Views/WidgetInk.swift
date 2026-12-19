import PulseDesignSystem
import SwiftUI

/// Les encres d'un widget. En couleur pleine, les jetons de la palette. En monochrome (`pulseMonochrome` : widget teinté ou
/// transparent, écran verrouillé, StandBy la nuit), iOS aplatit les couleurs et ne garde que l'opacité ou la luminance : les
/// styles hiérarchiques du premier plan, que le système teinte, et jamais un aplat sous un texte.
struct WidgetInk {
    let isMonochrome: Bool

    var text: AnyShapeStyle { style(PulsePalette.text, or: .primary) }
    var text2: AnyShapeStyle { style(PulsePalette.text2, or: .secondary) }
    var muted: AnyShapeStyle { style(PulsePalette.muted, or: .secondary) }
    var run: AnyShapeStyle { style(PulsePalette.run, or: .primary) }

    /// La teinte d'une zone de charge. En monochrome, le libellé de la zone porte seul le sens.
    func zone(_ zone: WidgetLoadZone?) -> AnyShapeStyle {
        guard let zone else { return muted }
        return style(zone.tint, or: .primary)
    }

    /// L'accent du thème, pour le texte d'une pastille.
    func accent(_ palette: AccentPalette) -> AnyShapeStyle {
        style(Color(palette.accent), or: .primary)
    }

    private func style(_ color: Color, or fallback: HierarchicalShapeStyle) -> AnyShapeStyle {
        isMonochrome ? AnyShapeStyle(fallback) : AnyShapeStyle(color)
    }
}

/// Le fond d'une pastille (« Allégée », le badge de la semaine) : l'accent pâle du thème (`palette.soft`) en couleur pleine. En
/// monochrome, un simple contour : un aplat sous le texte prendrait la même teinte que lui.
struct WidgetPillBackground: View {
    let palette: AccentPalette
    @Environment(\.pulseMonochrome) private var isMonochrome

    var body: some View {
        if isMonochrome {
            Capsule()
                .strokeBorder(.foreground, lineWidth: 1)
        } else {
            Capsule()
                .fill(palette.soft)
        }
    }
}

extension View {
    /// Une étiquette d'instrument dans un widget, comme `pulseEyebrow()` dans l'app : `PulseFont.eyebrow`, en capitales
    /// espacées, à l'encre grise du widget.
    func widgetEyebrow(_ ink: WidgetInk) -> some View {
        font(PulseFont.eyebrow)
            .textCase(.uppercase)
            .tracking(1.4)
            .foregroundStyle(ink.muted)
    }
}
