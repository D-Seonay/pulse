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

    /// Tous les épisodes, du plus récent au plus ancien, les doublons d'une même zone réunis en un seul (`PainRules.merged`,
    /// #277) : les épisodes actifs, et les épisodes guéris dont les périodes se chevauchent.
    public func episodes() async throws -> [PainEpisode] {
        PainRules.merged(try await repository.episodes())
    }

    /// Les épisodes, ou aucun si la lecture échoue : un calcul de séance ne s'arrête pas pour autant.
    public func episodesOrNone() async -> [PainEpisode] {
        (try? await episodes()) ?? []
    }

    /// Signale une douleur. Une zone déjà douloureuse garde son épisode, avec la nouvelle intensité : deux signalements de la même
    /// épaule ne font pas deux épisodes. Deux épisodes actifs de la zone venus d'un autre appareil prennent tous deux la nouvelle
    /// intensité ; l'épisode rendu est celui que Pulse montre.
    @discardableResult
    public func report(area: PainArea, intensity: PainIntensity) async throws -> PainEpisode {
        let now = now()
        let active = try await repository.episodes().filter { $0.isActive && $0.area == area }
        if !active.isEmpty {
            var updated: [PainEpisode] = []
            for var episode in active {
                episode.intensity = intensity
                episode.updatedAt = now
                try await repository.save(episode)
                updated.append(episode)
            }
            return PainRules.merged(updated)[0]
        }
        let episode = PainEpisode(area: area, intensity: intensity, startedAt: now, createdAt: now, updatedAt: now)
        try await repository.save(episode)
        return episode
    }

    /// Répond à « ça va mieux ? » pour l'épisode `id` et les autres épisodes actifs de sa zone (#277) ; « Guéri » les ferme tous.
    /// Un épisode disparu entre-temps ne fait rien.
    public func answer(_ answer: PainFollowUpAnswer, for id: UUID) async throws {
        let stored = try await repository.episodes()
        let now = now()
        for episode in Self.zone(of: id, in: stored) {
            try await repository.save(PainRules.answering(episode, with: answer, now: now))
        }
    }

    /// Enregistre un épisode corrigé à la main (zone, intensité, début, guérison). Une guérison avant le début est ramenée au
    /// début, un début dans le futur à maintenant. L'épisode corrigé est celui que Pulse montre : ses doublons, réunis avec lui
    /// à la lecture, sont supprimés (#277), une fois la correction enregistrée (un échec ne supprime rien).
    public func correct(_ episode: PainEpisode) async throws {
        var corrected = episode
        let now = now()
        corrected.startedAt = min(corrected.startedAt, now)
        if let healedAt = corrected.healedAt { corrected.healedAt = min(max(healedAt, corrected.startedAt), now) }
        corrected.updatedAt = now
        let duplicates = Self.zone(of: episode.id, in: try await repository.episodes()).filter { $0.id != episode.id }
        try await repository.save(corrected)
        for duplicate in duplicates {
            try await repository.delete(id: duplicate.id)
        }
    }

    /// Supprime l'épisode `id` et ses doublons : Pulse les montrait comme un seul (#277).
    public func delete(id: UUID) async throws {
        let zone = Self.zone(of: id, in: try await repository.episodes())
        for episode in zone where episode.id != id {
            try await repository.delete(id: episode.id)
        }
        try await repository.delete(id: id)
    }

    /// L'épisode `id` et ses doublons (`PainRules.groups`) : les autres épisodes actifs de sa zone, ou les épisodes guéris de sa
    /// zone qui chevauchent sa période ; aucun pour un identifiant inconnu.
    private static func zone(of id: UUID, in episodes: [PainEpisode]) -> [PainEpisode] {
        PainRules.groups(episodes).first { $0.contains { $0.id == id } } ?? []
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
