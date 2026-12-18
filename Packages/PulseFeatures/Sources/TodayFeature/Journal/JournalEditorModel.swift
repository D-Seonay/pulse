import Foundation
import Observation
import PulseDomain
import PulseServices

/// Les tags et la note d'un soir, enregistrés à chaque changement : la carte « Hier soir » de l'accueil et la fiche d'un jour
/// du carnet (issue #139). Les enregistrements rapprochés se suivent : le dernier état gagne.
@MainActor
@Observable
final class JournalEditorModel {
    /// Minuit du soir édité.
    private(set) var day: Date
    private(set) var tags: Set<JournalTag> = []
    /// Le texte du champ ; enregistré par `commitNote`.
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
    /// Appelé après chaque enregistrement réussi : le carnet relit ses jours.
    @ObservationIgnored var onSaved: (() -> Void)?
    @ObservationIgnored private var savedNote = ""
    @ObservationIgnored private var isSaving = false
    @ObservationIgnored private var needsSave = false
    /// La note de l'enregistrement en cours : une seconde fin de saisie pour la même note ne l'enregistre pas deux fois.
    @ObservationIgnored private var savingNote: String?

    init(service: JournalService, day: Date) {
        self.service = service
        self.day = day
    }

    /// Relit l'entrée de `day` ; un autre soir que celui affiché repart de zéro.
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
            // Une saisie arrivée pendant la lecture garde la main, comme une note en cours d'écriture.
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

    /// Les tags dans l'ordre du catalogue.
    var orderedTags: [JournalTag] {
        JournalTag.allCases.filter(tags.contains)
    }

    /// « Rien de particulier » reste exclusif : le choisir retire les autres, en choisir un autre le retire.
    func setTags(_ requested: Set<JournalTag>) async {
        let newTags = JournalTag.exclusive(requested, previous: tags)
        guard newTags != tags else { return }
        tags = newTags
        await save()
    }

    /// Enregistre la note si elle a changé (fin de saisie, champ quitté).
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
