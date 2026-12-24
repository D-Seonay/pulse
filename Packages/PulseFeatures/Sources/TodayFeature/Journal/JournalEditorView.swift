import PulseDesignSystem
import PulseDomain
import SwiftUI

#if os(iOS)
import UIKit
#endif

/// The evening tags as pills, and the optional note: saved as soon as they change. The note is saved at the end of editing
/// (« Terminé », field left), and also when the app leaves the foreground or the screen disappears with the keyboard still open: a
/// note being written is not lost if the app is closed or the tab changed (#208).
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
                    // The multiline field does not send « Terminé »: a line break counts as the end of editing.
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

    /// Saves the note when the app or the screen goes away. On iOS, the save is held by a background task: iOS does not suspend
    /// the app before it finishes.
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
/// A UIKit background task, ended only once: when the save finishes, or when iOS takes back the time it granted.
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
