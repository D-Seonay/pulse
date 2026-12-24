import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// The deload week as seen from Today (M6 spec §10). Monday November 2, PPL 3: Push.
@MainActor
struct TodayModelDeloadTests {
    /// Three calm weeks of 30 min, then seven days of 120 min up to yesterday: the ratio exceeds 1.5 yesterday and today.
    private func logRisingLoad(_ fixture: TodayFixture) async throws {
        let calendar = TodayClock.calendar
        let start = TodayClock.date("2026-10-05T18:00")
        for offset in 0..<28 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let minutes: Double = offset < 21 ? 30 : 120
            try await fixture.workouts.save(WorkoutSession(
                startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Séance", overallRPE: 6,
                durationMinutes: minutes, createdAt: date, updatedAt: date))
        }
    }

    @Test func aRisingLoadOffersADeload() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        try await logRisingLoad(fixture)
        let model = fixture.makeModel()
        await model.refresh()
        let offer = try #require(model.deloadOffer)
        #expect(offer.ratio >= 1.5)
        #expect(DeloadOfferCard.message(offer).contains("deux jours de suite"))
    }

    @Test func acceptingLightensTheCardAndTheLaunch() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        try await logRisingLoad(fixture)
        let model = fixture.makeModel()
        await model.refresh()
        let planned = try #require(model.session?.originalDay).exercises.reduce(0) { $0 + $1.sets }

        await model.decideDeload(true)
        #expect(model.deloadOffer == nil)
        guard case .strength(let card) = model.card else {
            Issue.record("Une carte de musculation était attendue, obtenu \(model.card)")
            return
        }
        #expect(card.badge == .deload && card.title == "Push, décharge")
        #expect(card.summary.setCount < planned)
        let launch = try #require(model.sessionLaunch(startsOriginal: false))
        #expect(launch.loadFactor == 0.9 && launch.applied.first?.kind == .deload)
    }

    @Test func decliningHidesTheOfferUntilSunday() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        try await logRisingLoad(fixture)
        let model = fixture.makeModel()
        await model.refresh()
        await model.decideDeload(false)
        #expect(model.deloadOffer == nil && model.session?.isDeload == false)
        #expect(model.sessionLaunch(startsOriginal: false)?.refused.first?.kind == .deload)
    }

    /// Onboarding dates from today (`adopt`), the history is two months: the oldest session is outside the 28 days,
    /// but Today reads the start of the history over all sessions, like Stats, and shows the ratio.
    @Test func theRatioReadsTheHistoryStartFromEverySession() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        let calendar = TodayClock.calendar
        for offset in [1, 8, 15, 22, 60] {
            let start = try #require(calendar.date(byAdding: .day, value: -offset, to: fixture.clock.now))
            try await fixture.workouts.save(WorkoutSession(
                startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse, status: .completed,
                title: "Push", overallRPE: 7, durationMinutes: 60, createdAt: start, updatedAt: start))
        }
        let model = fixture.makeModel()
        await model.refresh()
        guard case .ratio(let value, _, _, _) = model.load else {
            Issue.record("Un ratio était attendu, obtenu \(model.load)")
            return
        }
        #expect(value == 1)
    }

    /// Three weeks without a session then a normal week: the ratio is 4, but it is a comeback. Nothing is offered.
    @Test func aComebackWeekOffersNoDeload() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        let calendar = TodayClock.calendar
        for offset in Array(1...7) + [60] {
            let start = try #require(calendar.date(byAdding: .day, value: -offset, to: fixture.clock.now))
            try await fixture.workouts.save(WorkoutSession(
                startedAt: start, kind: .strength, source: .pulse, status: .completed, title: "Séance", overallRPE: 6,
                durationMinutes: 60, createdAt: start, updatedAt: start))
        }
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.deloadOffer == nil)
        guard case .ratio(let value, _, _, _) = model.load else {
            Issue.record("Un ratio était attendu, obtenu \(model.load)")
            return
        }
        #expect(value > 1.5, "Le ratio reste affiché")
    }
}
