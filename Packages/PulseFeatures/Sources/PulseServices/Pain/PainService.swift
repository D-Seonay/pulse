import Foundation
import PulseContent
import PulseDomain

/// The only path to pains during the year (#245): the home screen (« J'ai une douleur », the follow-up question), the
/// Profile (history, corrections) and the calculations of the day's session and the live session.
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

    /// All the episodes, from the most recent to the oldest, duplicates of the same area merged into one
    /// (`PainRules.merged`, #277): the active episodes, and the healed episodes whose periods overlap.
    public func episodes() async throws -> [PainEpisode] {
        PainRules.merged(try await repository.episodes())
    }

    /// The episodes, or none if the read fails: a session calculation does not stop for that.
    public func episodesOrNone() async -> [PainEpisode] {
        (try? await episodes()) ?? []
    }

    /// Reports a pain. An already painful area keeps its episode, with the new intensity: two reports of the same shoulder do
    /// not make two episodes. Two active episodes of the area coming from another device both take the new intensity; the
    /// returned episode is the one Pulse shows.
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

    /// Answers « ça va mieux ? » for episode `id` and the other active episodes of its area (#277); « Guéri » closes them all.
    /// An episode that disappeared meanwhile does nothing.
    public func answer(_ answer: PainFollowUpAnswer, for id: UUID) async throws {
        let stored = try await repository.episodes()
        let now = now()
        for episode in Self.zone(of: id, in: stored) {
            try await repository.save(PainRules.answering(episode, with: answer, now: now))
        }
    }

    /// Saves an episode corrected by hand (area, intensity, start, healing). A healing before the start is brought back to
    /// the start, a start in the future to now. The corrected episode is the one Pulse shows: its duplicates, merged with it
    /// at read time, are deleted (#277), once the correction is saved (a failure deletes nothing).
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

    /// Deletes episode `id` and its duplicates: Pulse showed them as one (#277).
    public func delete(id: UUID) async throws {
        let zone = Self.zone(of: id, in: try await repository.episodes())
        for episode in zone where episode.id != id {
            try await repository.delete(id: episode.id)
        }
        try await repository.delete(id: id)
    }

    /// Episode `id` and its duplicates (`PainRules.groups`): the other active episodes of its area, or the healed episodes of
    /// its area that overlap its period; none for an unknown identifier.
    private static func zone(of id: UUID, in episodes: [PainEpisode]) -> [PainEpisode] {
        PainRules.groups(episodes).first { $0.contains { $0.id == id } } ?? []
    }

    /// The routine day without the exercises that load an area of an active episode, and what changed; the saved program does
    /// not move.
    public func adjust(_ day: RoutineDay, profile: UserProfile?, episodes: [PainEpisode]) -> (day: RoutineDay, changes: [PainChange]) {
        PainAdjuster.adjust(day, activeAreas: PainRules.activeAreas(episodes),
                            avoiding: PainRules.effectiveAreas(profile: profile, episodes: episodes),
                            equipment: profile?.equipmentAccess ?? .fullGym, library: library)
    }

    /// The risk areas of a content exercise; none for a custom exercise.
    public func riskAreas(of reference: ExerciseReference) -> [PainArea] {
        reference.contentID.flatMap(library.exercise(id:))?.riskAreas ?? []
    }

    /// The exercises of `recent` (their last sessions, from the most recent to the oldest) that return after a healed pain
    /// and have not been redone since: their comeback is lightened (`LoadDropRule`).
    public func returningExercises(_ recent: [ExerciseReference: [RecentExerciseSession]], episodes: [PainEpisode],
                                   now: Date) -> Set<ExerciseReference> {
        guard episodes.contains(where: { !$0.isActive }) else { return [] }
        return Set(recent.compactMap { reference, sessions in
            PainRules.returningArea(riskAreas: riskAreas(of: reference), episodes: episodes, lastDoneAt: sessions.first?.startedAt,
                                    now: now, calendar: calendar) == nil ? nil : reference
        })
    }
}
