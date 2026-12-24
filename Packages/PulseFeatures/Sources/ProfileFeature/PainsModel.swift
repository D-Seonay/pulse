import CheckInFeature
import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The history of pains during the year (#245) in the Profile: active and past episodes, « J'ai une douleur », the correction
/// and deletion of an episode.
@MainActor
@Observable
public final class PainsModel {
    public private(set) var episodes: [PainEpisode] = []
    public private(set) var hasLoaded = false
    /// The read failure, shown at the top of the screen.
    public private(set) var errorMessage: String?
    /// The open sheet: a report or a correction.
    var form: PainEpisodeForm?

    private let service: PainService
    let calendar: Calendar
    let now: @Sendable () -> Date

    public init(service: PainService, calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.service = service
        self.calendar = calendar
        self.now = now
    }

    /// The current pains, from the oldest to the most recent.
    var active: [PainEpisode] { episodes.filter(\.isActive).sorted { $0.startedAt < $1.startedAt } }

    /// The healed pains, from the most recent to the oldest.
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

    /// « Depuis 4 jours » for a current pain; « 6 jours · guérie le 3 nov. » for a past pain.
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

    /// Saves the sheet: a new report, or the correction. Closed and reloaded on success; left open with its message otherwise.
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

    /// Deletes the episode of the open sheet.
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
