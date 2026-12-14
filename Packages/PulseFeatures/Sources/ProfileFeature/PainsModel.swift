import CheckInFeature
import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// L'historique des douleurs en cours d'année (#245) dans le Profil : les épisodes actifs et passés, « J'ai une douleur », la
/// correction et la suppression d'un épisode.
@MainActor
@Observable
public final class PainsModel {
    public private(set) var episodes: [PainEpisode] = []
    public private(set) var hasLoaded = false
    /// L'échec de la lecture, montré en haut de l'écran.
    public private(set) var errorMessage: String?
    /// La feuille ouverte : un signalement ou une correction.
    var form: PainEpisodeForm?

    private let service: PainService
    let calendar: Calendar
    let now: @Sendable () -> Date

    public init(service: PainService, calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.service = service
        self.calendar = calendar
        self.now = now
    }

    /// Les douleurs en cours, de la plus ancienne à la plus récente.
    var active: [PainEpisode] { episodes.filter(\.isActive).sorted { $0.startedAt < $1.startedAt } }

    /// Les douleurs guéries, de la plus récente à la plus ancienne.
    var past: [PainEpisode] {
        episodes.filter { !$0.isActive }.sorted { ($0.healedAt ?? $0.startedAt) > ($1.healedAt ?? $1.startedAt) }
    }

    public func load() async {
        do {
            episodes = try await service.episodes()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes douleurs.", bundle: .module)
        }
        hasLoaded = true
    }

    func advisesConsulting(_ episode: PainEpisode) -> Bool {
        PainRules.advisesConsulting(episode, now: now(), calendar: calendar)
    }

    /// « Depuis 4 jours » pour une douleur en cours ; « 6 jours · guérie le 3 nov. » pour une douleur passée.
    func duration(_ episode: PainEpisode) -> String {
        let days = PainRules.days(of: episode, now: now(), calendar: calendar)
        guard let healedAt = episode.healedAt else { return PainText.activeDuration(days: days) }
        let day = PulseDateText.formatted(healedAt, calendar: calendar, french: "d MMM", template: "dMMM")
        return String(localized: "\(PainText.pastDuration(days: days)) · guérie le \(day)", bundle: .module)
    }

    func openReport() {
        form = PainEpisodeForm(now: now())
    }

    func openEdit(_ episode: PainEpisode) {
        form = PainEpisodeForm(editing: episode, now: now())
    }

    /// Enregistre la feuille : un nouveau signalement, ou la correction. Fermée et relue en cas de succès ; ouverte avec son
    /// message sinon.
    func save() async {
        guard let form, form.canSave, let area = form.area, let intensity = form.intensity else { return }
        form.isSaving = true
        form.errorMessage = nil
        defer { form.isSaving = false }
        do {
            if let corrected = form.corrected() {
                try await service.correct(corrected)
            } else {
                try await service.report(area: area, intensity: intensity)
            }
        } catch {
            form.errorMessage = String(localized: "Pulse n'a pas pu enregistrer cette douleur.", bundle: .module)
            return
        }
        self.form = nil
        await load()
    }

    /// Supprime l'épisode de la feuille ouverte.
    func delete() async {
        guard let form, let id = form.original?.id else { return }
        do {
            try await service.delete(id: id)
        } catch {
            form.errorMessage = String(localized: "Pulse n'a pas pu supprimer cette douleur.", bundle: .module)
            return
        }
        self.form = nil
        await load()
    }
}
