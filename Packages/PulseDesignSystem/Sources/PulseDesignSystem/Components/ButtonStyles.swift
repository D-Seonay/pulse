import PulseDomain
import SwiftUI

/// Primary button: a full capsule in the theme accent (black on paper, white on black), with a highlight at the top.
/// Full width.
public struct PrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PulseButtonBody(configuration: configuration, kind: .primary)
    }
}

/// Secondary button: an empty capsule outlined by a hairline.
public struct SecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PulseButtonBody(configuration: configuration, kind: .secondary)
    }
}

/// Link button: text in the theme accent, no background.
public struct LinkButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PulseButtonBody(configuration: configuration, kind: .link)
    }
}

private struct PulseButtonBody: View {
    enum Kind { case primary, secondary, link }

    let configuration: ButtonStyleConfiguration
    let kind: Kind
    @Environment(\.pulseTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        let pressed = configuration.isPressed
        configuration.label
            .font(kind == .link ? .system(.body, weight: .semibold) : PulseFont.button)
            .foregroundStyle(foreground(palette))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: PulseMetrics.minButtonHeight)
            .background { background(palette) }
            .contentShape(Capsule())
            .scaleEffect(pressed && kind != .link ? 0.97 : 1)
            .opacity(isEnabled ? (pressed && kind == .link ? 0.6 : 1) : PulseMetrics.disabledOpacity)
            .pulseAnimation(.spring(response: 0.25, dampingFraction: 0.6), value: pressed)
            // A tick under the finger as soon as it is pressed: the button responds before the action even shows.
            .sensoryFeedback(.impact(weight: kind == .primary ? .medium : .light), trigger: pressed) { _, isDown in
                isDown && kind != .link
            }
    }

    /// A secondary or link button with a destructive role is drawn in the signal color: deleting or archiving stands out from
    /// a neutral button (issue #330). The primary button is never destructive.
    private func foreground(_ palette: AccentPalette) -> Color {
        switch kind {
        case .primary: Color(palette.accentInk)
        case .secondary: configuration.role == .destructive ? PulsePalette.signal : PulsePalette.text
        case .link: configuration.role == .destructive ? PulsePalette.signal : Color(palette.accent)
        }
    }

    @ViewBuilder
    private func background(_ palette: AccentPalette) -> some View {
        switch kind {
        case .primary:
            Capsule()
                .fill(Color(palette.accent))
                // A highlight at the top and a gray shade at the bottom: the button has the volume of a polished coin. On the ink black
                // of light mode, the highlight stays discreet.
                .overlay(Capsule().fill(LinearGradient(
                    colors: [.white.opacity(colorScheme == .dark ? 0.7 : 0.16), .clear, Color(palette.accent2).opacity(0.35)],
                    startPoint: .top, endPoint: .bottom)))
                .shadow(color: Color(palette.accent).opacity(isEnabled ? 0.18 : 0), radius: 18, y: 6)
        case .secondary:
            Capsule()
                .fill(PulsePalette.surface.opacity(0.6))
                .overlay(Capsule().strokeBorder(PulsePalette.strokeStrong, lineWidth: 1))
        case .link:
            Color.clear
        }
    }
}

#Preview {
    VStack(spacing: 10) {
        Button("Continuer") {}.buttonStyle(PrimaryButtonStyle())
        Button("Plus tard") {}.buttonStyle(SecondaryButtonStyle())
        Button("Continuer sans montre") {}.buttonStyle(LinkButtonStyle())
        Button("Désactivé") {}.buttonStyle(PrimaryButtonStyle()).disabled(true)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PulsePalette.background)
}
