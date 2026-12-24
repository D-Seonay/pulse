import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The « Hier soir » card on Today (issue #139): the evening's tags in one tap and an optional note. It folds for the day by
/// hand (« Replier »), or by itself once the evening is answered; folded, it shows what was noted and keeps the carnet link.
struct JournalCard: View {
    let model: JournalEditorModel
    let onOpenCarnet: () -> Void
    /// Midnight of the hidden evening, in seconds since the reference date; 0: nothing hidden.
    @AppStorage("today.journal.hiddenEvening") private var hiddenEvening: Double = 0
    /// The evening the user opened again after it folded itself; 0: none.
    @AppStorage("today.journal.openedEvening") private var openedEvening: Double = 0
    /// The evening found already answered when the card appeared; 0: none. Such an evening shows folded.
    @State private var answeredEvening: Double = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var dayKey: Double {
        model.day.timeIntervalSinceReferenceDate
    }

    /// Folded by hand, or answered before the card appeared and not opened again since. An evening being answered right now
    /// stays open: the card folds the next time Today shows it.
    private var isFolded: Bool {
        Self.isFolded(day: dayKey, hidden: hiddenEvening, opened: openedEvening, answered: answeredEvening)
    }

    nonisolated static func isFolded(day: Double, hidden: Double, opened: Double, answered: Double) -> Bool {
        hidden == day || (answered == day && opened != day)
    }

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                header
                if isFolded {
                    Text(JournalText.foldedSummary(tags: model.orderedTags, note: model.note))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text)
                        // Two lines, four at accessibility sizes: the summary stays readable without expanding.
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    JournalEditorView(model: model)
                    if model.explainsItself {
                        Text(String(localized: "Sert au carnet et à repérer ce qui pèse sur tes nuits. Ne change pas ton score.",
                                    bundle: .module))
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .pulseAnimation(.snappy, value: isFolded)
        .onAppear(perform: noteAnsweredEvening)
        .onChange(of: model.hasLoaded) { noteAnsweredEvening() }
        .onChange(of: model.day) { noteAnsweredEvening() }
        .accessibilityIdentifier(TodayIdentifiers.journalCard)
    }

    /// An evening that already has tags when the card shows up folds itself.
    private func noteAnsweredEvening() {
        guard model.hasLoaded, !model.tags.isEmpty, answeredEvening != dayKey else { return }
        answeredEvening = dayKey
    }

    private var header: some View {
        let title = Label(String(localized: "Hier soir", bundle: .module), systemImage: "moon.stars")
            .pulseEyebrow(PulsePalette.text2)
            .accessibilityAddTraits(.isHeader)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    title
                    HStack(spacing: 8) { foldButton; Spacer(minLength: 8); carnetButton }
                }
            } else {
                HStack(spacing: 8) { title; Spacer(minLength: 8); foldButton; carnetButton }
            }
        }
        .frame(minHeight: 44)
    }

    /// « Modifier » on a folded card, « Replier » on an open one: the chevron alone did not say what it did.
    private var foldButton: some View {
        Button {
            if isFolded {
                hiddenEvening = 0
                openedEvening = dayKey
            } else {
                hiddenEvening = dayKey
                openedEvening = 0
            }
        } label: {
            HStack(spacing: 4) {
                Text(isFolded ? String(localized: "Modifier", bundle: .module) : String(localized: "Replier", bundle: .module))
                    .font(.footnote.weight(.semibold))
                Image(systemName: isFolded ? "chevron.down" : "chevron.up")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(PulsePalette.text2)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(isFolded ? String(localized: "Afficher le journal d'hier soir", bundle: .module)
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
