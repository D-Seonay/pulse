import PulseWatchLink
import SwiftUI

/// Une valeur de la série réglable à la couronne (spec V2c §4.3 et §7). Un appui la sélectionne (cadre visible) et lui donne la
/// couronne ; chaque cran de la couronne est relayé comme un pas entier (`step`), le modèle applique le pas et les bornes de
/// `WatchCrownStepper`. Pour VoiceOver, c'est un élément ajustable : balayer vers le haut ou le bas fait le même pas.
/// Comme sur l'iPhone (`LiveSetRow`) : la proposition de l'iPhone est en encre atténuée avec un contour pointillé, une valeur
/// modifiée en blanc plein avec un contour continu ; la couleur n'est jamais le seul indice (M4 §14.3).
struct ValueField: View {
    /// Les crans de la couronne sont des entiers, sur une plage qu'aucun réglage n'atteint.
    private static let crownRange = -100_000.0...100_000.0
    /// Encre atténuée d'une proposition : gris clair, contraste d'environ 8:1 sur le noir.
    private static let proposedInk = Color(white: 0.64)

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
            .overlay { outline }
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
            .accessibilityHint(isProposed ? WatchSessionText.proposedHint : "")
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
        return isProposed ? Self.proposedInk : .white
    }

    /// Sélectionnée : cadre blanc plein de 2 pt. Sinon, pointillé pour une proposition, contour continu discret pour le reste.
    private var outline: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        let style = isSelected
            ? StrokeStyle(lineWidth: 2)
            : StrokeStyle(lineWidth: 1, dash: isProposed ? [3, 3] : [])
        let ink = isSelected ? Color.white : Color.white.opacity(isProposed ? 0.5 : 0.2)
        return shape.strokeBorder(ink, style: style)
    }

    /// Les valeurs de la couronne passent par des fractions entre deux crans : un pas n'est relayé qu'une fois un cran entier
    /// franchi depuis le dernier relayé. Un va-et-vient autour d'un demi-cran ne fait rien, et un pas refusé à une borne n'est
    /// pas rattrapé par le retour.
    private func relay(_ value: Double) {
        let delta = value - Double(detent)
        guard abs(delta) >= 1 else { return }
        let steps = Int(delta.rounded(.towardZero))
        detent += steps
        step(steps)
    }
}
