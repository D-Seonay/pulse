import PulseDesignSystem
import SwiftUI

/// A widget's inks. In full color, the palette tokens. In monochrome (`pulseMonochrome`: tinted or clear widget, Lock Screen,
/// StandBy at night), iOS flattens colors and keeps only opacity or luminance: the hierarchical foreground styles, which the
/// system tints, and never a flat fill under a text.
struct WidgetInk {
    let isMonochrome: Bool

    var text: AnyShapeStyle { style(PulsePalette.text, or: .primary) }
    var text2: AnyShapeStyle { style(PulsePalette.text2, or: .secondary) }
    var muted: AnyShapeStyle { style(PulsePalette.muted, or: .secondary) }
    var run: AnyShapeStyle { style(PulsePalette.run, or: .primary) }

    /// The tint of a load zone. In monochrome, the zone's label alone carries the meaning.
    func zone(_ zone: WidgetLoadZone?) -> AnyShapeStyle {
        guard let zone else { return muted }
        return style(zone.tint, or: .primary)
    }

    /// The theme accent, for the text of a pill.
    func accent(_ palette: AccentPalette) -> AnyShapeStyle {
        style(Color(palette.accent), or: .primary)
    }

    private func style(_ color: Color, or fallback: HierarchicalShapeStyle) -> AnyShapeStyle {
        isMonochrome ? AnyShapeStyle(fallback) : AnyShapeStyle(color)
    }
}

/// The background of a pill (« Allégée », the week badge): the theme's pale accent (`palette.soft`) in full color. In
/// monochrome, a plain outline: a flat fill under the text would take the same tint as the text.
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
    /// An instrument label in a widget, like `pulseEyebrow()` in the app: `PulseFont.eyebrow`, in spaced capitals, in the
    /// widget's gray ink.
    func widgetEyebrow(_ ink: WidgetInk) -> some View {
        font(PulseFont.eyebrow)
            .textCase(.uppercase)
            .tracking(1.4)
            .foregroundStyle(ink.muted)
    }
}
