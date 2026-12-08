import Foundation
import PulseContent
import PulseDomain

/// Le seul chemin vers les douleurs en cours d'année (#245) : l'accueil (« J'ai une douleur », la question de suivi), le
/// Profil (historique, corrections) et les calculs de la séance du jour et de la séance en direct.
public final class PainService: Sendable {
    private let repository: any PainEpisodeRepository
    private let library: ContentLibrary
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    public init(repository: any PainEpisodeRepository, library: ContentLibrary, calendar: Calendar,
                now: @escaping @Sendable () -> Date) {
        self.repository = repository
        self.library = library
        self.calendar = calendar
        self.now = now
    }

    /// Tous les épisodes, du plus récent au plus ancien.
    public func episodes() async throws -> [PainEpisode] {
        try await repository.episodes()
    }

    /// Les épisodes, ou aucun si la lecture échoue : un calcul de séance ne s'arrête pas pour autant.
    public func episodesOrNone() async -> [PainEpisode] {
        (try? await repository.episodes()) ?? []
    }

    /// Signale une douleur. Une zone déjà douloureuse garde son épisode, avec la nouvelle intensité : deux signalements de la même
    /// épaule ne font pas deux épisodes.
    @discardableResult
    public func report(area: PainArea, intensity: PainIntensity) async throws -> PainEpisode {
        let now = now()
        if var active = try await repository.episodes().first(where: { $0.isActive && $0.area == area }) {
            active.intensity = intensity
            active.updatedAt = now
            try await repository.save(active)
            return active
        }
        let episode = PainEpisode(area: area, intensity: intensity, startedAt: now, createdAt: now, updatedAt: now)
        try await repository.save(episode)
        return episode
    }

    /// Répond à « ça va mieux ? » pour l'épisode `id` ; « Guéri » le ferme. Un épisode disparu entre-temps ne fait rien.
    public func answer(_ answer: PainFollowUpAnswer, for id: UUID) async throws {
        guard let episode = try await repository.episodes().first(where: { $0.id == id }) else { return }
        try await repository.save(PainRules.answering(episode, with: answer, now: now()))
    }

    /// Enregistre un épisode corrigé à la main (zone, intensité, début, guérison). Une guérison avant le début est ramenée au
    /// début, un début dans le futur à maintenant.
    public func correct(_ episode: PainEpisode) async throws {
        var corrected = episode
        let now = now()
        corrected.startedAt = min(corrected.startedAt, now)
        if let healedAt = corrected.healedAt { corrected.healedAt = min(max(healedAt, corrected.startedAt), now) }
        corrected.updatedAt = now
        try await repository.save(corrected)
    }

    public func delete(id: UUID) async throws {
        try await repository.delete(id: id)
    }

    /// Le jour de routine sans les exercices qui sollicitent une zone d'un épisode actif, et ce qui a changé ; le programme
    /// enregistré ne bouge pas.
    public func adjust(_ day: RoutineDay, profile: UserProfile?, episodes: [PainEpisode]) -> (day: RoutineDay, changes: [PainChange]) {
        PainAdjuster.adjust(day, activeAreas: PainRules.activeAreas(episodes),
                            avoiding: PainRules.effectiveAreas(profile: profile, episodes: episodes),
                            equipment: profile?.equipmentAccess ?? .fullGym, library: library)
    }

    /// Les zones de risque d'un exercice du contenu ; aucune pour un exercice perso.
    public func riskAreas(of reference: ExerciseReference) -> [PainArea] {
        reference.contentID.flatMap(library.exercise(id:))?.riskAreas ?? []
    }

    /// Les exercices de `recent` (leurs dernières séances, de la plus récente à la plus ancienne) qui reviennent après une
    /// douleur guérie et pas encore refaits depuis : leur reprise est allégée (`LoadDropRule`).
    public func returningExercises(_ recent: [ExerciseReference: [RecentExerciseSession]], episodes: [PainEpisode],
                                   now: Date) -> Set<ExerciseReference> {
        guard episodes.contains(where: { !$0.isActive }) else { return [] }
        return Set(recent.compactMap { reference, sessions in
            PainRules.returningArea(riskAreas: riskAreas(of: reference), episodes: episodes, lastDoneAt: sessions.first?.startedAt,
                                    now: now, calendar: calendar) == nil ? nil : reference
        })
    }
}
