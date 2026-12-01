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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(content.message)
                .pulseEyebrow()
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Button(content.acceptButton, action: onAccept)
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(isBusy)
                    .accessibilityIdentifier(TodayIdentifiers.catchUpAccept)
                    .accessibilityHint(String(
                        localized: "Remplace la séance du jour ; celle d'hier passe rattrapée dans le Planning", bundle: .module))
                Button(content.keepButton, action: onKeep)
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(isBusy)
                    .accessibilityIdentifier(TodayIdentifiers.catchUpKeep)
            }
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
            Divider()
        }
    }
}
