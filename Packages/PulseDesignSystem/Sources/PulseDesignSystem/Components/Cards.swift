import PulseDomain
import SwiftUI

/// The halftone slab: the score card. A halftone of dots is printed on it: black ink on paper in light mode, silver on black
/// in dark mode. `heat` (0…100, usually the recovery score) sets its intensity: a nearly erased halftone at 0, a large halo
/// of dots at 100. Without `heat`, the slab takes a medium intensity. The halftone clears behind views marked
/// `opalClearing()` (headers, columns of small text): they stay legible whatever the shape of the slab.
public struct OpalCard<Content: View>: View {
    private let heat: Double?
    private let content: Content
    @Environment(\.colorScheme) private var colorScheme

    public init(heat: Double? = nil, @ViewBuilder content: () -> Content) {
        self.heat = heat
        self.content = content()
    }

    public var body: some View {
        let temperature = Self.temperature(for: heat)
        content
            .foregroundStyle(PulsePalette.opalInk)
            .padding(PulseMetrics.spacing + 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .backgroundPreferenceValue(OpalClearingKey.self) { anchors in
                GeometryReader { proxy in
                    HalftoneSlab(temperature: temperature, isDark: colorScheme == .dark, size: proxy.size,
                                 clearings: anchors.map { proxy[$0] })
                }
            }
            // The cleared areas only apply to this slab.
            .transformAnchorPreference(key: OpalClearingKey.self, value: .bounds) { value, _ in value = [] }
            .clipShape(shape)
            .overlay(shape.strokeBorder(LitEdge.gradient(strength: 1.6), lineWidth: 1))
            .shadow(color: PulsePalette.cardShadow, radius: 24, y: 10)
            .shadow(color: Color.white.opacity(colorScheme == .dark ? 0.1 * temperature : 0), radius: 34, y: 10)
            .accessibilityElement(children: .contain)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusHero, style: .continuous)
    }

    /// The light of the slab, from 0 to 1: the score scaled to 1, 0.55 without a score or if it is not finite.
    nonisolated static func temperature(for heat: Double?) -> Double {
        guard let heat, heat.isFinite else { return 0.55 }
        return min(max(heat, 0), 100) / 100
    }
}

/// The frames of the views to keep out of the halftone, in the slab that contains them.
struct OpalClearingKey: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    /// Clears the halftone of an `OpalCard` behind this view: the dots shrink until they vanish around it. For small gray text
    /// (uppercase headers, factor columns) that a dense halftone would make unreadable (#169).
    public func opalClearing() -> some View {
        anchorPreference(key: OpalClearingKey.self, value: .bounds) { [$0] }
    }
}

/// The slab background: light falls from the top right corner and grows with the score, never reaching the center where
/// the score is read; a veil of the slab background at the bottom keeps the factors legible, and the halftone clears behind
/// `opalClearing()` views. In dark mode, a very low diffuse glow softens the halftone; on paper, the ink is enough.
private struct HalftoneSlab: View {
    let temperature: Double
    let isDark: Bool
    let size: CGSize
    /// The frames to clear, in points within the slab.
    let clearings: [CGRect]

    var body: some View {
        let strength = 0.3 + 0.7 * temperature
        let spread = 0.18 + 0.3 * temperature
        ZStack {
            PulsePalette.opal
            if isDark {
                RadialGradient(colors: [Color.white.opacity(0.14 * strength), .clear],
                               center: UnitPoint(x: 0.92, y: 0.04), startRadius: 0, endRadius: 360)
            }
            HalftoneField(spacing: 6.5, maxRadius: 2.4, color: PulsePalette.ink.opacity(isDark ? 0.62 : 0.66)) { [size, clearings] point in
                let light = strength * Halftone.glow(at: point, center: CGPoint(x: 0.97, y: 0.0), spread: spread)
                let clearing = 1 - 0.95 * Halftone.glow(at: point, center: CGPoint(x: 0.5, y: 0.42), spread: 0.2)
                let text = Halftone.clearance(at: CGPoint(x: point.x * size.width, y: point.y * size.height), around: clearings)
                return light * clearing * text - 0.04
            }
            LinearGradient(colors: [.clear, PulsePalette.opal.opacity(0.7)], startPoint: .center, endPoint: .bottom)
        }
    }
}

/// Obsidian card: a matte graphite (a white sheet in light mode), outlined by a hairline. For everything else: it stays calm
/// to leave the intensity to the score slab and to the primary button.
public struct ObsidianCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .foregroundStyle(PulsePalette.text)
            .padding(PulseMetrics.spacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PulsePalette.surface, in: shape)
            .overlay(shape.strokeBorder(LitEdge.gradient(), lineWidth: 1))
            .shadow(color: PulsePalette.cardShadow, radius: 16, y: 6)
            .accessibilityElement(children: .contain)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous)
    }
}

/// The hairline of cards and buttons, in the ink of the appearance: sharp at the top, lighter at the bottom, like an edge lit
/// from above.
public enum LitEdge {
    public static func gradient(strength: Double = 1) -> LinearGradient {
        let ink = PulsePalette.ink
        return LinearGradient(
            colors: [ink.opacity(0.14 * strength), ink.opacity(0.07 * strength), ink.opacity(0.05 * strength)],
            startPoint: .top, endPoint: .bottom
        )
    }
}

#Preview {
    VStack(spacing: 10) {
        OpalCard(heat: 88) {
            Text("Dalle claire").font(PulseFont.title(.headline))
            Text("88 sur 100").font(.footnote).foregroundStyle(PulsePalette.opalMuted)
        }
        OpalCard(heat: 22) {
            Text("Dalle sombre").font(PulseFont.title(.headline))
        }
        ObsidianCard {
            Text("Carte obsidienne").font(.headline)
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PulsePalette.background)
}
