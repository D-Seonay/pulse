import CheckInFeature
import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The pains in progress during the year as seen from Today (#245).
struct TodayPainState {
    /// The episodes, active and healed, reloaded at each refresh.
    var episodes: [PainEpisode] = []
    /// The « J'ai une douleur » sheet: its state, new at each opening. It stays after closing, so the sheet does not
    /// empty during the animation.
    var form: PainEpisodeForm?
    /// The failure of the answer to the follow-up question, shown on its card.
    var followUpError: String?
    /// True while an answer is being saved: the buttons of the question stay disabled.
    var isAnswering = false
}

extension TodayModel {
    /// True when Today offers « J'ai une douleur »: with the pain service.
    var offersPainReport: Bool { environment.pains != nil }

    /// The pains in progress, from the oldest to the most recent.
    var activePains: [PainEpisode] {
        pain.episodes.filter(\.isActive).sorted { $0.startedAt < $1.startedAt }
    }

    /// The pain Pulse asks about this morning (every three days); `nil` without a question to ask.
    var painFollowUp: PainEpisode? {
        PainRules.followUpDue(pain.episodes, now: environment.now(), calendar: environment.calendar)
    }

    /// True when a pain in progress calls for the advice to see a professional.
    func advisesConsulting(_ episode: PainEpisode) -> Bool {
        PainRules.advisesConsulting(episode, now: environment.now(), calendar: environment.calendar)
    }

    /// « Depuis 4 jours ».
    func painDuration(_ episode: PainEpisode) -> String {
        PainText.activeDuration(days: PainRules.days(of: episode, now: environment.now(), calendar: environment.calendar))
    }

    /// Reloads the pains; a read that fails shows none.
    func refreshPains() async {
        guard let pains = environment.pains else { return }
        pain.episodes = await pains.episodesOrNone()
    }

    /// The exercises of `recent` that return after a healed pain: « Pourquoi » tells about their lightened return.
    func painReturns(in recent: [ExerciseReference: [RecentExerciseSession]]) -> Set<ExerciseReference> {
        environment.pains?.returningExercises(recent, episodes: pain.episodes, now: environment.now()) ?? []
    }

    /// Opens the « J'ai une douleur » sheet, empty.
    func openPainReport() {
        guard offersPainReport else { return }
        pain.form = PainEpisodeForm(now: environment.now())
        sheet = .painReport
    }

    /// Closes the sheet.
    func closePainReport() {
        if sheet == .painReport { sheet = nil }
    }

    /// Saves the pain of the sheet, closes it, then reloads Today: today's session already skips the area. A failure keeps
    /// the sheet open with its message.
    func savePainReport() async {
        guard let pains = environment.pains, let form = pain.form, let area = form.area, let intensity = form.intensity,
              !form.isSaving else { return }
        form.isSaving = true
        form.errorMessage = nil
        defer { form.isSaving = false }
        do {
            try await pains.report(area: area, intensity: intensity)
        } catch {
            form.errorMessage = String(localized: "Pulse n'a pas pu enregistrer ta douleur.", bundle: .module)
            return
        }
        closePainReport()
        await refreshAfterCurrentRead()
        environment.onDataChanged()
    }

    /// Answers « ça va mieux ? »; « Guéri » closes the episode and gives its exercises back to the next session, lightened the first time.
    func answerPainFollowUp(_ answer: PainFollowUpAnswer) async {
        guard let pains = environment.pains, let episode = painFollowUp, !pain.isAnswering else { return }
        pain.isAnswering = true
        defer { pain.isAnswering = false }
        pain.followUpError = nil
        do {
            try await pains.answer(answer, for: episode.id)
        } catch {
            pain.followUpError = String(localized: "Pulse n'a pas pu enregistrer ta réponse.", bundle: .module)
            return
        }
        PulseAnnouncement.post(answer == .healed
            ? String(localized: "Noté, douleur guérie.", bundle: .module)
            : String(localized: "Noté. Pulse te redemande dans 3 jours.", bundle: .module))
        await refreshAfterCurrentRead()
        environment.onDataChanged()
    }
}
