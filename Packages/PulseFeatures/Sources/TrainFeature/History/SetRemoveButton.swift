import PulseDesignSystem
import SwiftUI

/// The « Retirer » button of a set in a session correction (issue #330): visible next to « Série 2 », no longer
/// only on swipe. No confirmation: the set only goes at save, and « Annuler » keeps it.
struct SetRemoveButton: View {
    let number: Int
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label(String(localized: "Retirer", bundle: .module), systemImage: "trash")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.bad)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        // Borderless: in a form row, a button with the default style takes the whole row, and a tap on
        // a field would remove the set.
        .buttonStyle(.borderless)
        .accessibilityLabel(TrainText.removeSetLabel(number))
    }
}
