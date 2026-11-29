import PulseDesignSystem
import PulseDomain
import SwiftUI

/// La carte « Hier soir » de l'accueil (issue #139) : les tags de la soirée en un tap et une note facultative. Elle se replie
/// pour la journée (« Masquer ») ; repliée, il reste le lien vers le carnet.
struct JournalCard: View {
    let model: JournalEditorModel
    let onOpenCarnet: () -> Void
    /// Minuit du soir masqué, en secondes depuis la date de référence ; 0 : rien de masqué.
    @AppStorage("today.journal.hiddenEvening") private var hiddenEvening: Double = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isHidden: Bool {
        hiddenEvening == model.day.timeIntervalSinceReferenceDate
    }

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                header
                if !isHidden {
                    JournalEditorView(model: model)
                    Text(String(localized: "Sert au carnet et à repérer ce qui pèse sur tes nuits. Ne change pas ton score.",
                                bundle: .module))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .pulseAnimation(.snappy, value: isHidden)
        .accessibilityIdentifier(TodayIdentifiers.journalCard)
    }

    private var header: some View {
        let title = Label(String(localized: "Hier soir", bundle: .module), systemImage: "moon.stars")
            .pulseEyebrow(PulsePalette.text2)
            .accessibilityAddTraits(.isHeader)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    title
                    HStack(spacing: 8) { summary; Spacer(minLength: 8); hideButton; carnetButton }
                }
            } else {
                HStack(spacing: 8) { title; summary; Spacer(minLength: 8); hideButton; carnetButton }
            }
        }
        .frame(minHeight: 44)
    }

    /// Repliée, ce qui a été noté : « Alcool, Stress ».
    @ViewBuilder
    private var summary: some View {
        if isHidden, let tags = JournalText.list(model.orderedTags) {
            Text(tags)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .lineLimit(1)
        }
    }

    private var hideButton: some View {
        Button {
            hiddenEvening = isHidden ? 0 : model.day.timeIntervalSinceReferenceDate
        } label: {
            Image(systemName: isHidden ? "chevron.down" : "chevron.up")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(isHidden ? String(localized: "Afficher le journal d'hier soir", bundle: .module)
                            : String(localized: "Masquer le journal d'hier soir", bundle: .module))
    }

    private var carnetButton: some View {
        Button(action: onOpenCarnet) {
            HStack(spacing: 4) {
                Text(String(localized: "Carnet", bundle: .module))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                RowChevron()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(String(localized: "Ouvrir le carnet", bundle: .module))
        .accessibilityIdentifier(TodayIdentifiers.journalCarnet)
    }
}
