import Foundation
import Observation
import PulseDomain
import PulseServices

/// The tags and note of an evening, saved on every change: the « Hier soir » card on Today and the detail screen of a log day
/// (issue #139). Saves that come close together run in order: the last state wins.
@MainActor
@Observable
final class JournalEditorModel {
    /// Midnight of the evening being edited.
    private(set) var day: Date
    private(set) var tags: Set<JournalTag> = []
    /// The text of the field; saved by `commitNote`.
    var note = ""
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    /// The evenings already noted, counted up to `JournalEditorModel.explainedEvenings`; `nil` until read.
    private(set) var notedEvenings: Int?

    /// The Today card explains what the journal is for until this many evenings are noted.
    static let explainedEvenings = 3

    /// True while the card should still say what the journal is for: fewer than three evenings noted, or the count unknown.
    var explainsItself: Bool {
        (notedEvenings ?? 0) < Self.explainedEvenings
    }

    @ObservationIgnored private let service: JournalService
    /// Called after each successful save: the log reloads its days.
    @ObservationIgnored var onSaved: (() -> Void)?
    @ObservationIgnored private var savedNote = ""
    @ObservationIgnored private var isSaving = false
    @ObservationIgnored private var needsSave = false
    /// The note of the save in progress: a second end of editing for the same note does not save it twice.
    @ObservationIgnored private var savingNote: String?

    init(service: JournalService, day: Date) {
        self.service = service
        self.day = day
    }

    /// Reloads the entry for `day`; an evening other than the one shown starts from scratch.
    func load(day newDay: Date? = nil) async {
        if let newDay, newDay != day {
            day = newDay
            tags = []
            note = ""
            savedNote = ""
            hasLoaded = false
        }
        do {
            let entry = try await service.entry(for: day)
            // Input that arrived during the read keeps priority, like a note being written.
            guard !isSaving, !needsSave else { return }
            tags = Set(entry?.tags ?? [])
            let isTyping = note != savedNote
            savedNote = entry?.note ?? ""
            if !isTyping { note = savedNote }
            notedEvenings = try? await service.notedEveningCount(limit: Self.explainedEvenings)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire ton journal.", bundle: .module)
        }
        hasLoaded = true
    }

    /// The tags in catalog order.
    var orderedTags: [JournalTag] {
        JournalTag.allCases.filter(tags.contains)
    }

    /// « Rien de particulier » stays exclusive: choosing it removes the others, choosing another one removes it.
    func setTags(_ requested: Set<JournalTag>) async {
        let newTags = JournalTag.exclusive(requested, previous: tags)
        guard newTags != tags else { return }
        tags = newTags
        await save()
    }

    /// Saves the note if it changed (end of editing, field left).
    func commitNote() async {
        guard JournalEntry.cleanedNote(note) != JournalEntry.cleanedNote(savingNote ?? savedNote) else { return }
        await save()
    }

    private func save() async {
        needsSave = true
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        while needsSave {
            needsSave = false
            let currentNote = note
            savingNote = currentNote
            defer { savingNote = nil }
            do {
                try await service.save(day: day, tags: orderedTags, note: currentNote)
                savedNote = currentNote
                errorMessage = nil
                onSaved?()
            } catch {
                errorMessage = String(localized: "Pulse n'a pas pu enregistrer ton journal.", bundle: .module)
            }
        }
    }
}
