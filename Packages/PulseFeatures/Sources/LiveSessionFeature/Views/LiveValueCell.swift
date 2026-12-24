import PulseDesignSystem
import SwiftUI

/// A tappable value. Proposed by Pulse: gray in a dashed frame, like a suggestion; entered: in solid ink in a clean frame;
/// empty: faded. In black and white, the frame and the gray make the difference, not the color.
struct ValueCell: View {
    let text: String
    let isEmpty: Bool
    /// What VoiceOver says in place of the text: « 1 minute 30 » for « 1:30 ».
    var spokenText: String?
    let isProposed: Bool
    let isFocused: Bool
    let width: CGFloat?
    let label: String
    let hint: String
    let identifier: String
    /// The keypad's −/+ step for VoiceOver's « ajuster » gesture (`true` for up); `nil`: no gesture.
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
                // The hairline at 40% ink passes 3:1 on the card; it is the dashes, not the color, that say « proposé ».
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

/// VoiceOver's « ajuster » gesture, only when the value has a step: otherwise, the element would announce a gesture with no effect.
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
