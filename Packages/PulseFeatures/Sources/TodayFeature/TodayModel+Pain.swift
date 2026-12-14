import CheckInFeature
import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Les douleurs en cours d'année vues de l'accueil (#245).
struct TodayPainState {
    /// Les épisodes, actifs et guéris, relus à chaque actualisation.
    var episodes: [PainEpisode] = []
    /// La feuille « J'ai une douleur » : son état, neuf à chaque ouverture. Il reste après la fermeture, pour ne pas vider la
    /// feuille pendant l'animation.
    var form: PainEpisodeForm?
    /// L'échec de la réponse à la question de suivi, montré sur sa carte.
    var followUpError: String?
    /// Vrai pendant l'enregistrement d'une réponse : les boutons de la question restent inactifs.
    var isAnswering = false
}

extension TodayModel {
    /// Vrai quand l'accueil offre « J'ai une douleur » : avec le service des douleurs.
    var offersPainReport: Bool { environment.pains != nil }

    /// Les douleurs en cours, de la plus ancienne à la plus récente.
    var activePains: [PainEpisode] {
        pain.episodes.filter(\.isActive).sorted { $0.startedAt < $1.startedAt }
    }

    /// La douleur dont Pulse demande des nouvelles ce matin (tous les trois jours) ; `nil` sans question à poser.
    var painFollowUp: PainEpisode? {
        PainRules.followUpDue(pain.episodes, now: environment.now(), calendar: environment.calendar)
    }

    /// Vrai quand une douleur en cours appelle le conseil de consulter.
    func advisesConsulting(_ episode: PainEpisode) -> Bool {
        PainRules.advisesConsulting(episode, now: environment.now(), calendar: environment.calendar)
    }

    /// « Depuis 4 jours ».
    func painDuration(_ episode: PainEpisode) -> String {
        PainText.activeDuration(days: PainRules.days(of: episode, now: environment.now(), calendar: environment.calendar))
    }

    /// Relit les douleurs ; une lecture qui échoue n'en montre aucune.
    func refreshPains() async {
        guard let pains = environment.pains else { return }
        pain.episodes = await pains.episodesOrNone()
    }

    /// Les exercices de `recent` qui reviennent après une douleur guérie : « Pourquoi » dit leur reprise allégée.
    func painReturns(in recent: [ExerciseReference: [RecentExerciseSession]]) -> Set<ExerciseReference> {
        environment.pains?.returningExercises(recent, episodes: pain.episodes, now: environment.now()) ?? []
    }

    /// Ouvre la feuille « J'ai une douleur », vide.
    func openPainReport() {
        guard offersPainReport else { return }
        pain.form = PainEpisodeForm(now: environment.now())
        sheet = .painReport
    }

    /// Ferme la feuille.
    func closePainReport() {
        if sheet == .painReport { sheet = nil }
    }

    /// Enregistre la douleur de la feuille, la ferme, puis relit l'accueil : la séance du jour écarte déjà la zone. Un échec garde
    /// la feuille ouverte avec son message.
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

    /// Répond à « ça va mieux ? » ; « Guéri » ferme l'épisode et rend ses exercices à la séance suivante, allégés la première fois.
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
