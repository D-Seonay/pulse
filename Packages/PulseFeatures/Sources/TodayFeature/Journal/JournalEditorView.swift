import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Les tags du soir en pilules, et la note facultative : enregistrés dès qu'ils changent. La note l'est à la fin de la saisie
/// (« Terminé », champ quitté), et aussi quand l'app quitte le premier plan ou que l'écran disparaît clavier encore ouvert : une
/// note en cours d'écriture n'est pas perdue si l'app est fermée ou l'onglet changé (#208).
struct JournalEditorView: View {
    let model: JournalEditorModel
    @FocusState private var isNoteFocused: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            MultiChoicePills(options: JournalTag.allCases.map { (value: $0, label: JournalText.title($0)) },
                             selection: Binding(get: { model.tags }, set: { tags in Task { await model.setTags(tags) } }),
                             groupLabel: String(localized: "Ce qui a marqué la soirée", bundle: .module))
                .accessibilityIdentifier(TodayIdentifiers.journalTags)
            TextField(String(localized: "Un mot sur la soirée (facultatif)", bundle: .module), text: $model.note, axis: .vertical)
                .lineLimit(1...4)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .background(PulsePalette.surface2, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny))
                .focused($isNoteFocused)
                .submitLabel(.done)
                .onSubmit { Task { await model.commitNote() } }
                .onChange(of: isNoteFocused) { _, focused in
                    if !focused { Task { await model.commitNote() } }
                }
                .onChange(of: model.note) { _, note in
                    // Le champ multiligne n'envoie pas « Terminé » : un retour à la ligne vaut fin de saisie.
                    if note.contains("\n") {
                        model.note = note.replacingOccurrences(of: "\n", with: "")
                        isNoteFocused = false
                    } else if note.count > JournalEntry.noteLimit {
                        model.note = String(note.prefix(JournalEntry.noteLimit))
                    }
                }
                .accessibilityIdentifier(TodayIdentifiers.journalNote)
            if let error = model.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .pulseAnnounceError(model.errorMessage)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await model.commitNote() } }
        }
        .onDisappear { Task { await model.commitNote() } }
    }
}
