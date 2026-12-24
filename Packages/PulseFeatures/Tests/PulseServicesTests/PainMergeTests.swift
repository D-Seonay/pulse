import Foundation
import PulseDomain
import PulseServices
import Testing

/// A pain repository whose save can fail; deletions go through.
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

/// Duplicate episodes of the same area (#277): healed together or on two devices, corrected to another area, and a
/// correction that fails.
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

    /// Two active episodes closed together by « Guéri »: Profile › Past pains shows only one.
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

    /// Healed on two devices two days apart: a single episode, from the earliest start to the latest healing. Two episodes
    /// that do not overlap stay two, and another area stays apart.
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
        // From the most recent start to the oldest.
        #expect(episodes.map(\.startedAt) == episodes.map(\.startedAt).sorted(by: >))
    }

    /// Deleting the merged history row deletes the two healed episodes it joins.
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

    /// Correcting the area of a merged episode: a single episode remains, in the new area.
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

    /// A correction that does not save deletes nothing: both episodes stay.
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
