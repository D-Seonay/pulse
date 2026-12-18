import PulseDesignSystem
import SwiftUI

/// Le bouton « Retirer » d'une série dans la correction d'une séance (issue #330) : visible à côté de « Série 2 », plus
/// seulement au balayage. Sans confirmation : la série ne part qu'à l'enregistrement, et « Annuler » la garde.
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
        // Sans bordure : dans une ligne de formulaire, un bouton au style par défaut prend toute la ligne, et un toucher sur
        // un champ retirerait la série.
        .buttonStyle(.borderless)
        .accessibilityLabel(TrainText.removeSetLabel(number))
    }
}
