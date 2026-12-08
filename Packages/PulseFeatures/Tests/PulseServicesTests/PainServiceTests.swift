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
