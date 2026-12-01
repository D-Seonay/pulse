import PulseDesignSystem
import SwiftUI

/// La question en tête de la carte « Séance du jour » le lendemain d'une séance manquée : faire celle d'hier, ou garder celle
/// du jour. Une erreur de rattrapage s'affiche dessous.
struct CatchUpPrompt: View {
    let content: CatchUpPromptContent
    let error: String?
    var isBusy = false
    let onAccept: () -> Void
    let onKeep: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(content.message)
                .pulseEyebrow()
                .accessibilityAddTraits(.isHeader)
            buttons
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
            Divider()
        }
        // Le message apparaît sous les boutons, sur la carte qui reste là : l'annonce suit son changement.
        .pulseAnnounceError(error)
    }

    /// Côte à côte, empilés aux tailles d'accessibilité.
    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button(content.acceptButton, action: onAccept)
                .buttonStyle(SecondaryButtonStyle())
                .disabled(isBusy)
                .accessibilityIdentifier(TodayIdentifiers.catchUpAccept)
                .accessibilityHint(content.acceptHint)
            Button(content.keepButton, action: onKeep)
                .buttonStyle(SecondaryButtonStyle())
                .disabled(isBusy)
                .accessibilityIdentifier(TodayIdentifiers.catchUpKeep)
        }
    }
}
