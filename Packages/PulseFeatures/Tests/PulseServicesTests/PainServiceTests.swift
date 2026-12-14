import Foundation
import PulseDomain
import PulseServices
import Testing

/// Le service des douleurs en cours d'année (#245) : signaler, répondre à la question du matin, corriger, supprimer.
struct PainServiceTests {
    private let clock = MutableClock("2026-11-02T08:00")
    private let repository = InMemoryPainEpisodeRepository()

    private func service() -> PainService {
        let clock = clock
        return PainService(repository: repository, library: .bundled, calendar: TestClock.calendar, now: { clock.now })
    }

    @Test func reportingTheSameZoneTwiceKeepsOneEpisode() async throws {
        let pains = service()
        let first = try await pains.report(area: .shoulders, intensity: .discomfort)
        clock.set(date: clock.now.addingTimeInterval(86_400))
        let second = try await pains.report(area: .shoulders, intensity: .unusable)
        let episodes = try await pains.episodes()
        #expect(second.id == first.id && episodes.count == 1)
        #expect(episodes.first?.intensity == .unusable && episodes.first?.startedAt == TestClock.date("2026-11-02T08:00"))
        try await pains.report(area: .knees, intensity: .pain)
        #expect(try await pains.episodes().count == 2)
    }

    @Test func healedClosesTheEpisodeAndANewPainOpensAnother() async throws {
        let pains = service()
        let episode = try await pains.report(area: .knees, intensity: .pain)
        clock.set(date: clock.now.addingTimeInterval(3 * 86_400))
        try await pains.answer(.better, for: episode.id)
        #expect(try await pains.episodes().first?.isActive == true)
        try await pains.answer(.healed, for: episode.id)
        let healed = try #require(try await pains.episodes().first)
        #expect(!healed.isActive && healed.healedAt == clock.now)
        try await pains.report(area: .knees, intensity: .discomfort)
        #expect(try await pains.episodes().filter(\.isActive).count == 1)
    }

    @Test func aCorrectionKeepsTheDatesInOrder() async throws {
        let pains = service()
        var episode = try await pains.report(area: .wrists, intensity: .pain)
        episode.startedAt = TestClock.date("2026-12-01T08:00")
        episode.healedAt = TestClock.date("2026-10-01T08:00")
        try await pains.correct(episode)
        let corrected = try #require(try await pains.episodes().first)
        #expect(corrected.startedAt == clock.now && corrected.healedAt == clock.now)
        try await pains.delete(id: episode.id)
        #expect(try await pains.episodes().isEmpty)
    }

    // MARK: - Deux épisodes actifs pour la même zone (#277)

    /// Deux appareils hors ligne ont chacun ouvert un épisode pour l'épaule : le premier le 28 octobre (« Je ne peux pas
    /// l'utiliser »), le second le 30, mis à jour le 1er novembre (« Gêne », question posée ce jour-là).
    private func saveTwoShoulderEpisodes() async throws -> (older: PainEpisode, newer: PainEpisode) {
        let older = PainEpisode(area: .shoulders, intensity: .unusable, startedAt: TestClock.date("2026-10-28T08:00"),
                                createdAt: TestClock.date("2026-10-28T08:00"), updatedAt: TestClock.date("2026-10-28T08:00"))
        let newer = PainEpisode(area: .shoulders, intensity: .discomfort, startedAt: TestClock.date("2026-10-30T08:00"),
                                lastAskedAt: TestClock.date("2026-11-01T08:00"), createdAt: TestClock.date("2026-10-30T08:00"),
                                updatedAt: TestClock.date("2026-11-01T08:00"))
        try await repository.save(older)
        try await repository.save(newer)
        return (older, newer)
    }

    @Test func twoActiveEpisodesOfTheSameZoneReadAsOne() async throws {
        let pains = service()
        let (older, _) = try await saveTwoShoulderEpisodes()
        let healed = PainEpisode(area: .shoulders, intensity: .pain, startedAt: TestClock.date("2026-09-01T08:00"),
                                 healedAt: TestClock.date("2026-09-10T08:00"), createdAt: TestClock.date("2026-09-01T08:00"),
                                 updatedAt: TestClock.date("2026-09-10T08:00"))
        try await repository.save(healed)
        try await pains.report(area: .knees, intensity: .pain)

        let episodes = try await pains.episodes()
        #expect(episodes.count == 3)
        let shoulder = try #require(episodes.first { $0.isActive && $0.area == .shoulders })
        // Le plus ancien début, l'intensité la plus récente, la dernière question posée.
        #expect(shoulder.id == older.id && shoulder.startedAt == older.startedAt)
        #expect(shoulder.intensity == .discomfort && shoulder.lastAskedAt == TestClock.date("2026-11-01T08:00"))
        #expect(episodes.contains(healed))
        #expect(await pains.episodesOrNone() == episodes)
    }

    @Test func healedClosesEveryActiveEpisodeOfTheZone() async throws {
        let pains = service()
        let (older, newer) = try await saveTwoShoulderEpisodes()
        clock.set("2026-11-05T08:00")
        let asked = try #require(PainRules.followUpDue(try await pains.episodes(), now: clock.now, calendar: TestClock.calendar))
        #expect(asked.id == older.id)
        try await pains.answer(.better, for: asked.id)
        #expect(try await repository.episodes().allSatisfy { $0.lastAskedAt == clock.now })
        #expect(PainRules.followUpDue(try await pains.episodes(), now: clock.now, calendar: TestClock.calendar) == nil)

        try await pains.answer(.healed, for: newer.id)
        #expect(try await repository.episodes().allSatisfy { !$0.isActive })
        #expect(try await pains.episodes().filter(\.isActive).isEmpty)
    }

    @Test func reportingAZoneWithTwoActiveEpisodesUpdatesBoth() async throws {
        let pains = service()
        let (older, _) = try await saveTwoShoulderEpisodes()
        let reported = try await pains.report(area: .shoulders, intensity: .pain)
        #expect(reported.id == older.id && reported.intensity == .pain && reported.startedAt == older.startedAt)
        let stored = try await repository.episodes()
        #expect(stored.count == 2 && stored.allSatisfy { $0.intensity == .pain })
    }

    @Test func correctingOrDeletingTheMergedEpisodeActsOnTheWholeZone() async throws {
        let pains = service()
        _ = try await saveTwoShoulderEpisodes()
        var merged = try #require(try await pains.episodes().first)
        merged.intensity = .pain
        try await pains.correct(merged)
        let stored = try await repository.episodes()
        #expect(stored.count == 1 && stored.first?.id == merged.id && stored.first?.intensity == .pain)
        #expect(stored.first?.startedAt == TestClock.date("2026-10-28T08:00"))

        _ = try await saveTwoShoulderEpisodes()
        let shown = try #require(try await pains.episodes().first { $0.isActive })
        try await pains.delete(id: shown.id)
        #expect(try await repository.episodes().filter(\.isActive).isEmpty)
    }

    @Test func theAdjustedDayFollowsTheActiveEpisodesOnly() async throws {
        let pains = service()
        let day = LiveFixtures.day([LiveFixtures.exercise(.content(id: "overhead-press-barbell"))])
        let healed = PainEpisode(area: .shoulders, intensity: .pain, startedAt: .t0, healedAt: .t0, createdAt: .t0, updatedAt: .t0)
        #expect(pains.adjust(day, profile: nil, episodes: [healed]).changes.isEmpty)
        var active = healed
        active.healedAt = nil
        #expect(pains.adjust(day, profile: nil, episodes: [active]).day.exercises.isEmpty)
    }
}
