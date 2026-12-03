import PulseWatchLink
import SwiftUI

/// Une valeur de la série réglable à la couronne (spec V2c §4.3 et §7). Un appui la sélectionne (cadre visible) et lui donne la
/// couronne ; chaque cran de la couronne est relayé comme un pas entier (`step`), le modèle applique le pas et les bornes de
/// `WatchCrownStepper`. Pour VoiceOver, c'est un élément ajustable : balayer vers le haut ou le bas fait le même pas.
/// La proposition de l'iPhone est dans la couleur d'accent, une valeur modifiée en couleur neutre (M4 §14.3).
struct ValueField: View {
    /// Les crans de la couronne sont des entiers, sur une plage qu'aucun réglage n'atteint.
    private static let crownRange = -100_000.0...100_000.0

    let field: WatchValueField
    let text: String
    let name: String
    let spokenValue: String
    let isProposed: Bool
    let isMissing: Bool
    var focus: FocusState<WatchValueField?>.Binding
    let isSelected: Bool
    let select: () -> Void
    let step: (Int) -> Void

    @State private var crown = 0.0
    @State private var detent = 0

    var body: some View {
        Text(text)
            .font(.title3.weight(.semibold).monospacedDigit())
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(minWidth: 44, minHeight: 40)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isSelected ? Color.white : Color.clear, lineWidth: 2)
            }
            .contentShape(.rect)
            .onTapGesture(perform: select)
            .focusable(isSelected)
            .focused(focus, equals: field)
            .focusEffectDisabled()
            .digitalCrownRotation(
                $crown, from: Self.crownRange.lowerBound, through: Self.crownRange.upperBound, by: 1, sensitivity: .low,
                isContinuous: false, isHapticFeedbackEnabled: true
            )
            .onChange(of: crown) { _, value in relay(value) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityValue(spokenValue)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, select)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
            .accessibilityIdentifier(WatchAccessibilityID.field(field))
    }

    private var color: Color {
        if isMissing { return WatchStyle.secondary }
        return isProposed ? .accentColor : .white
    }

    /// Les valeurs de la couronne passent par des fractions entre deux crans : seul le cran le plus proche compte.
    private func relay(_ value: Double) {
        let next = Int(value.rounded())
        let steps = next - detent
        detent = next
        if steps != 0 { step(steps) }
    }
}
