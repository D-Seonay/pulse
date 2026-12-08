import CheckInFeature
import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Testing

/// L'historique des douleurs dans le Profil (#245) : en cours et passées, signaler, corriger, supprimer.
@MainActor
struct PainsModelTests {
    private let repository = InMemoryPainEpisodeRepository()

    private func model() -> PainsModel {
        let service = PainService(repository: repository, library: .bundled, calendar: ProfileTestClock.calendar,
                                  now: { ProfileTestClock.now })
        return PainsModel(service: service, calendar: ProfileTestClock.calendar, now: { ProfileTestClock.now })
    }

    private func episode(_ area: PainArea, started: Date, healed: Date? = nil) -> PainEpisode {
        PainEpisode(area: area, intensity: .pain, startedAt: started, healedAt: healed, createdAt: started, updatedAt: started)
    }

    @Test func activeAndPastPainsAreListedApartWithTheirDuration() async throws {
        try await repository.save(episode(.knees, started: ProfileTestClock.date(2026, 11, 2, hour: 9),
                                          healed: ProfileTestClock.date(2026, 11, 8, hour: 9)))
        try await repository.save(episode(.shoulders, started: ProfileTestClock.date(2026, 11, 16, hour: 9)))
        let pains = model()
        await pains.load()
        #expect(pains.active.map(\.area) == [.shoulders] && pains.past.map(\.area) == [.knees])
        #expect(pains.duration(pains.active[0]) == "Depuis 4 jours")
        #expect(pains.duration(pains.past[0]) == "6 jours · guérie le 8 nov.")
        #expect(!pains.advisesConsulting(pains.active[0]))
    }

    @Test func aReportThenACorrectionThenADeletion() async throws {
        let pains = model()
        await pains.load()
        #expect(pains.episodes.isEmpty && pains.hasLoaded)
        pains.openReport()
        let report = try #require(pains.form)
        report.area = .wrists
        report.intensity = .discomfort
        await pains.save()
        #expect(pains.form == nil && pains.active.map(\.area) == [.wrists])

        pains.openEdit(pains.active[0])
        let edit = try #require(pains.form)
        edit.intensity = .unusable
        edit.isHealed = true
        await pains.save()
        #expect(pains.active.isEmpty && pains.past.first?.intensity == .unusable)

        pains.openEdit(try #require(pains.past.first))
        await pains.delete()
        #expect(pains.form == nil && pains.episodes.isEmpty)
    }
}
