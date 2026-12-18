import PulseDesignSystem
import PulseDomain
import SwiftUI

#if os(iOS)
import UIKit
#endif

/// Les tags du soir en pilules, et la note facultative : enregistrés dès qu'ils changent. La note l'est à la fin de la saisie
/// (« Terminé », champ quitté), et aussi quand l'app quitte le premier plan ou que l'écran disparaît clavier encore ouvert : une
/// note en cours d'écriture n'est pas perdue si l'app est fermée ou l'onglet changé (#208).
struct JournalEditorView: View {
    let model: JournalEditorModel
    @FocusState private var isNoteFocused: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        let selection = Binding(get: { model.tags }, set: { tags in Task { await model.setTags(tags) } })
        VStack(alignment: .leading, spacing: 12) {
            // The most common answer comes first, on its own, then the tags in two labelled groups: eleven pills in one block
            // took a long scan every morning.
            VStack(alignment: .leading, spacing: 10) {
                MultiChoicePills(options: [(value: JournalTag.nothing, label: JournalText.title(.nothing))], selection: selection)
                ForEach(JournalText.tagGroups, id: \.title) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PulsePalette.text2)
                            .accessibilityHidden(true)
                        MultiChoicePills(options: group.tags.map { (value: $0, label: JournalText.title($0)) }, selection: selection,
                                         groupLabel: group.title)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(localized: "Ce qui a marqué la soirée", bundle: .module))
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
            if phase != .active { commitNoteLeavingTheScreen() }
        }
        .onDisappear { commitNoteLeavingTheScreen() }
    }

    /// Enregistre la note quand l'app ou l'écran s'en va. Sur iOS, l'enregistrement est tenu par une tâche d'arrière-plan : iOS
    /// ne suspend pas l'app avant qu'il ait fini.
    private func commitNoteLeavingTheScreen() {
        #if os(iOS)
        let background = JournalBackgroundTask()
        Task {
            await model.commitNote()
            background.end()
        }
        #else
        Task { await model.commitNote() }
        #endif
    }
}

#if os(iOS)
/// Une tâche d'arrière-plan d'UIKit, terminée une seule fois : à la fin de l'enregistrement, ou quand iOS reprend le temps
/// accordé.
@MainActor
private final class JournalBackgroundTask {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Note du journal") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
#endif
