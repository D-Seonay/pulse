import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// L'allure cible de la course du jour sur l'accueil (#244), tirée des sorties enregistrées.
@MainActor
struct TodayModelRunPaceTests {
    /// La carte de course et « Pourquoi » disent l'allure cible tirée des sorties récentes ; sans sortie, pas de cible.
    @Test func runCardAndWhyShowThePaceTargetOfRecentRuns() async throws {
        let fixture = TodayFixture(at: "2026-11-02T08:00")
        try await fixture.adopt("runner-strength")
        let model = fixture.makeModel()
        await model.refresh()
        guard case .run(let empty) = model.card else {
            Issue.record("Une carte de course était attendue, obtenu \(model.card)")
            return
        }
        #expect(empty.pace == nil)

        let start = TodayClock.date("2026-10-30T18:00")
        try await fixture.workouts.save(WorkoutSession(
            startedAt: start, endedAt: start.addingTimeInterval(1_800), kind: .run, source: .pulse, status: .completed,
            title: "Course", durationMinutes: 30, distanceMeters: 5_000, createdAt: start, updatedAt: start))
        await model.refresh()
        guard case .run(let card) = model.card else {
            Issue.record("Une carte de course était attendue, obtenu \(model.card)")
            return
        }
        // Un 5 km en 30:00 : allure 6:00/km, la sortie facile vise 7:00 à 7:30/km.
        #expect(card.pace == "Allure cible 7:00\u{2013}7:30 /km")
        #expect(card.launch.paceTarget?.source == RunPaceEffort(meters: 5_000, seconds: 1_800, date: start))
        let pace = try #require(model.why?.changes.last)
        #expect(pace.title == "Allure cible 7:00\u{2013}7:30 /km" && pace.detail == "D'après ton 5 km en 30:00 du 30 oct.")
    }
}
