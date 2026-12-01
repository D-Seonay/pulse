import CheckInFeature
import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

@MainActor
struct TodayModelTests {
    @Test func refreshScoresAndShowsMondayPush() async throws {
        let fixture = TodayFixture()
        let program = try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard case .scored(let recovery) = model.score else {
            Issue.record("Un score était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(recovery.category == .optimal)
        #expect(model.session?.plannedDay == .strength(program.days[0]))
        guard case .strength(let card) = model.card else {
            Issue.record("Une carte de musculation était attendue, obtenu \(model.card)")
            return
        }
        #expect(card.title == "Push")
        #expect(card.badge == .planned)
        #expect(card.summary.setCount == 19)
        #expect(model.factors.count == 3)
        #expect(model.marker == nil)
        #expect(model.lastSync == TodayClock.date("2026-11-02T08:00"))
        #expect(model.lastSyncText == "08:00")
        #expect(!model.isLoading)
    }

    @Test func theSessionCardLoadsUntilTheFirstRead() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        // Avant la première lecture, la carte ne dit pas « Aucune séance prévue » à quelqu'un qui a un programme.
        #expect(model.card == .loading)
        #expect(model.sessionLaunch(startsOriginal: false) == nil)
        await model.refresh()
        guard case .strength = model.card else {
            Issue.record("Une carte de musculation était attendue, obtenu \(model.card)")
            return
        }
    }

    @Test func refreshWithoutProgramPlansNothing() async throws {
        let fixture = TodayFixture()
        try await fixture.profiles.save(UserProfile(createdAt: fixture.clock.now))
        let model = fixture.makeModel()
        #expect(model.card == .loading)
        await model.refresh()
        #expect(model.session?.plannedDay == .noProgram)
        #expect(model.card == .noProgram)
    }

    @Test func restDayShowsTheNextSession() async throws {
        let fixture = TodayFixture(at: "2026-11-03T08:00")
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard case .rest(let next, let suggestsMobility) = model.card else {
            Issue.record("Un repos était attendu, obtenu \(model.card)")
            return
        }
        #expect(next?.weekday == .wednesday)
        #expect(!suggestsMobility)
        // Issue #168 : « demain » le lendemain, comme le Planning ; le jour de la semaine au-delà.
        let shown = try #require(next)
        #expect(SessionCard.nextSessionText(shown, today: .tuesday) == "Prochaine séance : \(shown.day.name), demain")
        #expect(SessionCard.nextSessionText(shown, today: .monday) == "Prochaine séance : \(shown.day.name), mercredi")
    }

    @Test func refreshFillsLoadAndTrends() async {
        let model = TodayFixture().makeModel()
        await model.refresh()
        #expect(model.load == .hidden)
        #expect(model.trends.count == 3)
    }

    @Test func canOpenNightOnlyWithASleepValue() async {
        let model = TodayFixture().makeModel()
        #expect(!model.canOpenNight, "avant la première lecture, la tuile n'a rien à ouvrir")
        await model.refresh()
        #expect(model.canOpenNight)

        let empty = TodayFixture(scenario: .noData).makeModel()
        await empty.refresh()
        #expect(!empty.canOpenNight)
    }

    /// Un rappel de coucher touché demande l'écran Nuit : chaque demande change le compteur que la vue suit.
    @Test func requestNightBumpsTheCounter() {
        let model = TodayFixture().makeModel()
        #expect(model.nightRequests == 0)
        model.requestNight()
        #expect(model.nightRequests == 1)
        model.requestNight()
        #expect(model.nightRequests == 2)
    }

    /// Les dernières nuits datent de plus de 14 jours : la tuile n'en montre aucune, mais l'écran Nuit, qui parcourt les 60
    /// jours du cache, en a ; la tuile l'ouvre donc quand même.
    @Test func canOpenNightWithOnlyOlderNightsInTheCache() async throws {
        let fixture = TodayFixture(scenario: .threeNights, at: "2026-11-02T08:00")
        let model = fixture.makeModel()
        await model.refresh()
        fixture.clock.set("2026-11-22T08:00")
        await model.refresh()
        let sleep = try #require(model.trends.first { $0.factor == .sleep })
        #expect(sleep.values.allSatisfy { $0 == nil })
        #expect(model.canOpenNight)
    }

    @Test func refreshShowsTheLoadRatioAfterFourWeeks() async throws {
        let fixture = TodayFixture()
        let calendar = TodayClock.calendar
        let onboarded = try #require(calendar.date(byAdding: .day, value: -40, to: fixture.clock.now))
        try await fixture.profiles.save(UserProfile(onboardingCompletedAt: onboarded, createdAt: onboarded, updatedAt: onboarded))
        for offset in [1, 8, 15, 22] {
            let start = try #require(calendar.date(byAdding: .day, value: -offset, to: fixture.clock.now))
            try await fixture.workouts.save(WorkoutSession(
                startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse, status: .completed,
                title: "Push", overallRPE: 7, durationMinutes: 60, createdAt: start, updatedAt: start))
        }
        let model = fixture.makeModel()
        await model.refresh()
        let advice = "Tu peux maintenir ce rythme cette semaine."
        #expect(model.load == .ratio(value: 1, valueText: "1", zoneTitle: "Zone optimale", advice: advice))
    }

    @Test func greetingWithoutFirstName() async {
        let model = TodayFixture().makeModel()
        await model.refresh()
        #expect(model.greeting == "Bonjour")
    }

    @Test func greetingWithFirstName() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3", firstName: "Mathéo")
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.greeting == "Bonjour Mathéo")
    }

    @Test func checkInFromToday() async throws {
        let fixture = TodayFixture(scenario: .threeNights)
        let model = fixture.makeModel()
        await model.refresh()
        guard case .needsCheckIn = model.score else {
            Issue.record("Un check-in était attendu, obtenu \(String(describing: model.score))")
            return
        }
        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        await model.submitCheckIn()
        guard case .scored(let recovery) = model.score else {
            Issue.record("Un score estimé était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(recovery.isEstimated)
        #expect(model.marker == "Estimé")
        #expect(model.factors.allSatisfy { $0.isMissing })
    }

    @Test func checkInFormIsEmptyAfterASuccessfulSubmit() async {
        let fixture = TodayFixture(scenario: .threeNights)
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        await model.submitCheckIn()
        #expect(model.checkIn.selection.isEmpty)
    }

    @Test func checkInFormStartsEmptyOnTheNextDay() async {
        let fixture = TodayFixture(scenario: .threeNights)
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3, .pain: 2]
        fixture.clock.set("2026-11-03T08:00")
        await model.refresh()
        guard case .needsCheckIn = model.score else {
            Issue.record("Un check-in était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(model.checkIn.selection.isEmpty)
        #expect(model.checkIn.answers == nil)
    }

    @Test func checkInAnswersSurviveARefreshOnTheSameDay() async {
        let fixture = TodayFixture(scenario: .threeNights)
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3, .pain: 2]
        fixture.clock.set("2026-11-02T09:30")
        await model.refresh()
        #expect(model.checkIn.selection == [.sleep: 3, .pain: 2])
    }

    @Test func checkInIsIgnoredOverAScore() async throws {
        let fixture = TodayFixture()
        let model = fixture.makeModel()
        await model.refresh()
        let before = model.score
        model.checkIn.selection = [.sleep: 1, .pain: 1, .motivation: 1]
        await model.submitCheckIn()
        #expect(model.score == before)
    }

    @Test func incompleteCheckInChangesNothing() async {
        let fixture = TodayFixture(scenario: .threeNights)
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3]
        await model.submitCheckIn()
        guard case .needsCheckIn = model.score else {
            Issue.record("Le check-in devait rester à faire, obtenu \(String(describing: model.score))")
            return
        }
    }

    @Test func beforeDayStartKeepsYesterdayOnly() async {
        let fixture = TodayFixture(at: "2026-11-02T03:00")
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.score == .beforeDayStart(yesterday: nil))
        #expect(model.factors.isEmpty)
    }

    @Test func refreshWithFailingSourceKeepsCachedScore() async {
        let fixture = TodayFixture()
        let model = fixture.makeModel()
        #expect(!model.scoreFailed)
        await model.refresh()
        let scored = model.score
        #expect(!model.scoreFailed, "Un score calculé n'est pas un échec")
        #expect(model.lastSync == TodayClock.date("2026-11-02T08:00"))

        await fixture.source.setFails(true)
        fixture.clock.set("2026-11-02T09:00")
        await model.refresh()
        guard case .scored(let recovery) = model.score, case .scored(let first)? = scored else {
            Issue.record("Le score en cache était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(recovery.category == .optimal)
        #expect(recovery.score == first.score)
        #expect(model.lastSync == TodayClock.date("2026-11-02T08:00"))
    }

    @Test func dateTextIsFrench() async {
        let model = TodayFixture().makeModel()
        await model.refresh()
        #expect(model.dateText == "lundi 2 novembre")
    }

    @Test func whyIsAvailableOnceScored() async throws {
        let scored = TodayFixture()
        try await scored.adopt("ppl-3")
        let model = scored.makeModel()
        #expect(model.why == nil)
        await model.refresh()
        #expect(model.why != nil)
        model.openWhy()
        #expect(model.isShowingWhy)

        let empty = TodayFixture(scenario: .noData).makeModel()
        await empty.refresh()
        #expect(empty.why == nil)
        empty.openWhy()
        #expect(!empty.isShowingWhy)
    }
}
