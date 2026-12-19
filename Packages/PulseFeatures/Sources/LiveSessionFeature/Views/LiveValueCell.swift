import PulseDesignSystem
import SwiftUI

/// Une valeur touchable. Proposée par Pulse : grise dans un cadre pointillé, comme une suggestion ; saisie : à l'encre pleine
/// dans un cadre net ; vide : estompée. En noir et blanc, c'est le cadre et le gris qui font la différence, pas la couleur.
struct ValueCell: View {
    let text: String
    let isEmpty: Bool
    /// Ce que VoiceOver dit à la place du texte : « 1 minute 30 » pour « 1:30 ».
    var spokenText: String?
    let isProposed: Bool
    let isFocused: Bool
    let width: CGFloat?
    let label: String
    let hint: String
    let identifier: String
    /// Le pas −/+ du clavier pour le geste « ajuster » de VoiceOver (`true` vers le haut) ; `nil` : pas de geste.
    var adjust: ((Bool) -> Void)?
    let action: () -> Void
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let accent = Color(PulsePalette.accent(for: theme).accent)
        Button(action: action) {
            Text(text)
                .font(PulseFont.value(.title2, weight: .bold))
                .padding(.horizontal, 4)
                .foregroundStyle(isEmpty ? PulsePalette.muted : (isProposed ? PulsePalette.text2 : PulsePalette.text))
                .pulseNumericTransition(value: Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: width)
                .frame(maxWidth: width == nil ? .infinity : nil, minHeight: LiveSetRow.targetHeight)
                .background(isFocused ? PulsePalette.surface2 : PulsePalette.surface, in: shape)
                // Le filet à 40 % d'encre passe 3:1 sur la carte ; c'est le pointillé, pas la couleur, qui dit « proposé ».
                .overlay(shape.strokeBorder(isFocused ? accent : PulsePalette.ink.opacity(0.4),
                                            style: StrokeStyle(lineWidth: isFocused ? 2 : 1, dash: isProposed && !isFocused ? [3, 3] : [])))
                .contentShape(shape)
        }
        .buttonStyle(LivePressStyle())
        .pulseAnimation(.snappy(duration: 0.18), value: isFocused)
        .accessibilityLabel(label)
        .accessibilityValue(LiveSetRow.cellSpokenValue(text: spokenText ?? text, isEmpty: isEmpty, isProposed: isProposed))
        .accessibilityHint(hint)
        .accessibilityAddTraits(isFocused ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        .modifier(AdjustableValue(adjust: adjust))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
    }
}

/// Le geste « ajuster » de VoiceOver, seulement quand la valeur a un pas : sinon, l'élément annoncerait un geste sans effet.
struct AdjustableValue: ViewModifier {
    let adjust: ((Bool) -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let adjust {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjust(true)
                case .decrement: adjust(false)
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}
