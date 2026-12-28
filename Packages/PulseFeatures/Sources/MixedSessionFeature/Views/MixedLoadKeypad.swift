import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The keypad of a station load, the minimal copy of the live session's `NumericKeypad` (LiveSessionFeature, not importable
/// here): the same 56 pt keys and layout, digits, comma, delete, −/+ by the exercise's increment and « OK ». The top bar says
/// what is edited; « OK » and the chevron close it.
struct MixedLoadKeypad: View {
    let title: String
    /// « 1,25 », said « 1,25 kilo »: the −/+ step in the displayed unit.
    let step: (text: String, spoken: String)
    let onKey: (MixedLoadInput.Key) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Button(action: onClose) {
                    Image(systemName: "chevron.down")
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text2)
                        .frame(width: PulseMetrics.minButtonHeight, height: PulseMetrics.minButtonHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Fermer le clavier", bundle: .module))
            }
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow { digit(1); digit(2); digit(3); stepKey(.minus) }
                GridRow { digit(4); digit(5); digit(6); stepKey(.plus) }
                GridRow { digit(7); digit(8); digit(9); deleteKey }
                GridRow { commaKey; digit(0); okKey.gridCellColumns(2) }
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .pulseAnnounce(title)
    }

    private func digit(_ value: Int) -> some View {
        MixedKeypadKey(label: Text("\(value)"), spoken: "\(value)") { onKey(.digit(value)) }
    }

    private var commaKey: some View {
        MixedKeypadKey(label: Text(verbatim: PulseLocale.current.decimalSeparator ?? ","),
                       spoken: String(localized: "Virgule", bundle: .module)) { onKey(.comma) }
    }

    private var deleteKey: some View {
        MixedKeypadKey(label: Text(Image(systemName: "delete.left")), spoken: String(localized: "Effacer", bundle: .module)) {
            onKey(.delete)
        }
    }

    private func stepKey(_ key: MixedLoadInput.Key) -> some View {
        let isMinus = key == .minus
        return MixedKeypadKey(label: Text((isMinus ? MixedScreenText.minus : "+") + step.text),
                              spoken: isMinus ? String(localized: "Retirer \(step.spoken)", bundle: .module)
                                  : String(localized: "Ajouter \(step.spoken)", bundle: .module)) { onKey(key) }
    }

    private var okKey: some View {
        MixedKeypadKey(label: Text(String(localized: "OK", bundle: .module)), spoken: String(localized: "OK", bundle: .module),
                       isProminent: true, action: onClose)
    }
}

private struct MixedKeypadKey: View {
    let label: Text
    let spoken: String
    var isProminent = false
    let action: () -> Void
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        Button(action: action) {
            label
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(isProminent ? Color(palette.accentInk) : PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: PulseMetrics.minButtonHeight)
                .background(isProminent ? Color(palette.accent) : PulsePalette.surface2, in: shape)
                .overlay(shape.strokeBorder(PulsePalette.ink.opacity(isProminent ? 0 : 0.35), lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
    }
}
