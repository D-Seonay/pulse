import PulseDomain
import SwiftUI

/// The top of the « Argentique » screen: a halftone of dots lit by a halo that drifts slowly, like the light of an enlarger
/// on a print; on paper, the halftone is printed in ink. To be placed behind the content, on the `background` fill.
/// `intensity` (0…1) makes it more discreet on secondary screens. It stays still when « Réduire les animations » is on.
public struct AuraBackground: View {
    private let intensity: Double
    @Environment(\.pulseTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var phase = 0.0

    public init(intensity: Double = 1) {
        self.intensity = min(max(intensity, 0), 1)
    }

    public var body: some View {
        let tint = Color(PulsePalette.accent(for: theme).accent)
        ZStack(alignment: .top) {
            // The halo: a very low glow that slides from right to left, white on black, a light shadow on paper.
            RadialGradient(colors: [tint.opacity(colorScheme == .dark ? 0.16 : 0.05), tint.opacity(0.02), .clear],
                           center: UnitPoint(x: 0.85 - 0.35 * phase, y: 0.05), startRadius: 0, endRadius: 320)
            DotGrid(tint: tint.opacity(colorScheme == .dark ? 0.38 : 0.2))
        }
        .frame(height: 420)
        .mask(LinearGradient(colors: [.black, .black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom))
        .opacity(intensity)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        // The halo drifts as long as « Réduire les animations » is off, and stops if the setting changes while on screen.
        .onChange(of: reduceMotion, initial: true) { _, reduced in
            if reduced {
                PulseMotion.perform(nil, reduceMotion: true) { phase = 0 }
            } else {
                PulseMotion.perform(.easeInOut(duration: 14).repeatForever(autoreverses: true), reduceMotion: false) { phase = 1 }
            }
        }
    }
}

/// The halftone at the top of the screen: tiny dots, bigger under the halo. It does not move, only the halo drifts:
/// redrawing it on every frame would cost battery for a barely visible motion.
private struct DotGrid: View {
    let tint: Color

    var body: some View {
        HalftoneField(spacing: 11, maxRadius: 1.6, color: tint) { point in
            0.12 + 0.88 * Halftone.glow(at: point, center: CGPoint(x: 0.7, y: 0.05), spread: 0.45)
        }
    }
}

public extension View {
    /// The background of a main screen: black, and the halftone lit at the top. `aura` (0…1) sets its intensity, 0 turns it off.
    func pulseScreenBackground(aura: Double = 1) -> some View {
        background {
            ZStack {
                PulsePalette.background
                if aura > 0 {
                    AuraBackground(intensity: aura)
                }
            }
            .ignoresSafeArea()
        }
    }
}

#Preview {
    ZStack {
        PulsePalette.background
        AuraBackground()
    }
    .ignoresSafeArea()
}
