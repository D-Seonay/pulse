import Foundation
import PulseDomain
import PulseServices
import Testing

/// Un dépôt de douleurs dont l'enregistrement peut échouer ; les suppressions passent.
private actor SaveFailingPainRepository: PainEpisodeRepository {
    struct Failure: Error {}
    let base = InMemoryPainEpisodeRepository()
    var failsOnSave = false

    func setFailsOnSave(_ value: Bool) {
        failsOnSave = value
    }

    func episodes() async throws -> [PainEpisode] {
        try await base.episodes()
    }

    func save(_ episode: PainEpisode) async throws {
        if failsOnSave { throw Failure() }
        try await base.save(episode)
    }

    func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }
}

/// Les épisodes en double d'une même zone (#277) : guéris ensemble ou sur deux appareils, corrigés vers une autre zone, et une
/// correction qui échoue.
struct PainMergeTests {
    private let clock = MutableClock("2026-11-10T08:00")

    private func episode(_ area: PainArea = .shoulders, started: String, healed: String? = nil,
                         updated: String? = nil) -> PainEpisode {
        PainEpisode(area: area, intensity: .pain, startedAt: TestClock.date(started), healedAt: healed.map(TestClock.date),
                    createdAt: TestClock.date(started), updatedAt: TestClock.date(updated ?? healed ?? started))
    }

    private func service(_ repository: any PainEpisodeRepository) -> PainService {
        let clock = clock
        return PainService(repository: repository, library: .bundled, calendar: TestClock.calendar, now: { clock.now })
    }

    /// Deux épisodes actifs fermés ensemble par « Guéri » : Profil › Douleurs passées n'en montre qu'un.
    @Test func twoEpisodesHealedTogetherShowAsOne() async throws {
        let repository = InMemoryPainEpisodeRepository()
        let pains = service(repository)
        let older = episode(started: "2026-10-28T08:00")
        try await repository.save(older)
        try await repository.save(episode(started: "2026-10-30T08:00"))
        try await pains.answer(.healed, for: older.id)
        let episodes = try await pains.episodes()
        #expect(episodes.count == 1)
        #expect(episodes.first?.id == older.id && episodes.first?.startedAt == older.startedAt)
        #expect(episodes.first?.healedAt == clock.now)
        #expect(try await repository.episodes().count == 2)
    }

    /// Guéris sur deux appareils à deux jours d'écart : un seul épisode, du début le plus ancien à la guérison la plus tardive.
    /// Deux épisodes qui ne se chevauchent pas restent deux, et une autre zone reste à part.
    @Test func overlappingHealedEpisodesOfAZoneMergeAndOthersStay() async throws {
        let repository = InMemoryPainEpisodeRepository(episodes: [
            episode(started: "2026-10-28T08:00", healed: "2026-11-05T08:00"),
            episode(started: "2026-10-30T08:00", healed: "2026-11-07T08:00"),
            episode(started: "2026-09-01T08:00", healed: "2026-09-10T08:00"),
            episode(.knees, started: "2026-10-29T08:00", healed: "2026-11-06T08:00")
        ])
        let episodes = try await service(repository).episodes()
        #expect(episodes.count == 3)
        let shoulder = try #require(episodes.first { $0.area == .shoulders && $0.startedAt == TestClock.date("2026-10-28T08:00") })
        #expect(shoulder.healedAt == TestClock.date("2026-11-07T08:00"))
        #expect(episodes.contains { $0.area == .shoulders && $0.startedAt == TestClock.date("2026-09-01T08:00") })
        #expect(episodes.contains { $0.area == .knees })
        // Du plus récent au plus ancien début.
        #expect(episodes.map(\.startedAt) == episodes.map(\.startedAt).sorted(by: >))
    }

    /// Supprimer la ligne fusionnée de l'historique supprime les deux épisodes guéris qu'elle réunit.
    @Test func deletingAMergedHealedEpisodeDeletesBoth() async throws {
        let repository = InMemoryPainEpisodeRepository(episodes: [
            episode(started: "2026-10-28T08:00", healed: "2026-11-05T08:00"),
            episode(started: "2026-10-30T08:00", healed: "2026-11-07T08:00")
        ])
        let pains = service(repository)
        let shown = try #require(try await pains.episodes().first)
        try await pains.delete(id: shown.id)
        #expect(try await repository.episodes().isEmpty)
    }

    /// Corriger la zone d'un épisode fusionné : un seul épisode reste, dans la nouvelle zone.
    @Test func correctingTheZoneOfAMergedEpisodeKeepsOneEpisode() async throws {
        let repository = InMemoryPainEpisodeRepository(episodes: [episode(started: "2026-10-28T08:00"),
                                                                  episode(started: "2026-10-30T08:00")])
        let pains = service(repository)
        var merged = try #require(try await pains.episodes().first)
        merged.area = .knees
        try await pains.correct(merged)
        let stored = try await repository.episodes()
        #expect(stored.count == 1 && stored.first?.id == merged.id && stored.first?.area == .knees)
        #expect(try await pains.episodes().filter { $0.isActive && $0.area == .shoulders }.isEmpty)
    }

    /// Une correction qui ne s'enregistre pas ne supprime rien : les deux épisodes restent.
    @Test func aFailedCorrectionDeletesNothing() async throws {
        let repository = SaveFailingPainRepository()
        try await repository.save(episode(started: "2026-10-28T08:00"))
        try await repository.save(episode(started: "2026-10-30T08:00"))
        let pains = service(repository)
        var merged = try #require(try await pains.episodes().first)
        merged.intensity = .unusable
        await repository.setFailsOnSave(true)
        await #expect(throws: SaveFailingPainRepository.Failure.self) { try await pains.correct(merged) }
        #expect(try await repository.episodes().count == 2)
    }
}
