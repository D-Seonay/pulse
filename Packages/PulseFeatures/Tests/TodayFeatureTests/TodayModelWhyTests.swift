import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// The model's « Pourquoi » screen: the content follows the score, today's check-in and the choice of session.
@MainActor
struct TodayModelWhyTests {
    @Test func whyFollowsTheBadNight() async throws {
        let fixture = TodayFixture(scenario: .badNight)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        let why = try #require(model.why)
        #expect(why.changes.first?.pill == "\u{2212}4")
        #expect(why.restoreTitle == "Rétablir la séance d'origine")

        await model.chooseOriginalSession(true)
        #expect(model.why?.restoreTitle == "Revenir à l'ajustée")
    }

    /// On a measured day, optimal or normal: the screen lists the day's load increases, read without writing anything.
    @Test func whyListsTheLoadIncreasesOfTheDay() async throws {
        let fixture = TodayFixture(scenario: .goodNight)
        try await fixture.adopt("ppl-3")
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let last = TodayClock.date("2026-10-28T18:00")
        let sets = (0..<4).map { index in
            WorkoutSet(order: index, exercise: bench, exerciseName: "Développé couché", setType: .working, actualWeightKg: 60,
                       actualReps: 10, rpe: 8, completedAt: last)
        }
        try await fixture.workouts.save(WorkoutSession(startedAt: last, endedAt: last.addingTimeInterval(3_600), kind: .strength,
                                                       source: .pulse, status: .completed, title: "Push", sets: sets,
                                                       createdAt: last, updatedAt: last))
        let model = fixture.makeModel()
        await model.refresh()
        let changes = try #require(model.why).changes
        let load = try #require(changes.first { $0.pill.hasPrefix("+") && $0.title.contains("kg sur 4 séries") })
        #expect(load.pill == "+2,5")
        #expect(!changes.contains { $0.title == "Charges inchangées" })
        // Nothing was written: no session in progress.
        #expect(await fixture.liveSession.current() == nil)
    }

    /// A comeback lowers the loads: the screen says so in one line, with the load difference (issue #149).
    @Test func whyListsALoadDropOfTheDay() async throws {
        let fixture = TodayFixture(scenario: .goodNight)
        try await fixture.adopt("ppl-3")
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let last = TodayClock.date("2026-09-01T18:00")
        let sets = (0..<4).map { index in
            WorkoutSet(order: index, exercise: bench, exerciseName: "Développé couché", setType: .working, actualWeightKg: 60,
                       actualReps: 10, completedAt: last)
        }
        try await fixture.workouts.save(WorkoutSession(startedAt: last, endedAt: last.addingTimeInterval(3_600), kind: .strength,
                                                       source: .pulse, status: .completed, title: "Push", sets: sets,
                                                       createdAt: last, updatedAt: last))
        let model = fixture.makeModel()
        await model.refresh()
        let changes = try #require(model.why).changes
        let drop = try #require(changes.first { $0.title.hasPrefix("Développé couché à la barre — Reprise après") })
        #expect(drop.pill.hasPrefix("\u{2212}"))
        #expect(!changes.contains { $0.title.hasPrefix("Charges de la dernière fois") })
    }

    /// A fatigue day raises nothing, but a comeback still lowers: the screen says the drop, not « Charges inchangées ».
    @Test func whyListsALoadDropOnAFatigueDay() async throws {
        let fixture = TodayFixture(scenario: .badNight)
        try await fixture.adopt("ppl-3")
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let last = TodayClock.date("2026-09-01T18:00")
        let sets = (0..<4).map { index in
            WorkoutSet(order: index, exercise: bench, exerciseName: "Développé couché", setType: .working, actualWeightKg: 60,
                       actualReps: 10, completedAt: last)
        }
        try await fixture.workouts.save(WorkoutSession(startedAt: last, endedAt: last.addingTimeInterval(3_600), kind: .strength,
                                                       source: .pulse, status: .completed, title: "Push", sets: sets,
                                                       createdAt: last, updatedAt: last))
        let model = fixture.makeModel()
        await model.refresh()
        let changes = try #require(model.why).changes
        let drop = try #require(changes.first { $0.title.hasPrefix("Développé couché à la barre — Reprise après") })
        #expect(drop.pill.hasPrefix("\u{2212}"))
        #expect(!changes.contains { $0.title == "Charges inchangées" })
    }

    @Test func whySaysWhenNoSetReachedTheTopOfItsRange() async throws {
        let fixture = TodayFixture(scenario: .goodNight)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        let changes = try #require(model.why).changes
        #expect(changes.last?.title == "Charges de la dernière fois : aucune série n'a atteint le haut de sa fourchette")
    }

    /// A session in progress: « Valider et démarrer » becomes « Reprendre la séance ».
    @Test func whyOffersToResumeARunningSession() async throws {
        let fixture = TodayFixture(scenario: .goodNight)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.why?.primaryAction == .startSession)
        _ = try await fixture.liveSession.start(try #require(model.shownSessionLaunch()))
        await model.refresh()
        #expect(model.why?.primaryAction == .resumeSession)
        #expect(model.why?.primaryAction?.title == "Reprendre la séance")
    }

    /// A finished session: no more start button, no more loads of the day.
    @Test func whyDropsTheStartButtonAndTheLoadsOnceTheSessionIsDone() async throws {
        let fixture = TodayFixture(scenario: .goodNight)
        try await fixture.adopt("ppl-3")
        let start = TodayClock.date("2026-11-02T06:30")
        try await fixture.workouts.save(WorkoutSession(
            startedAt: start, endedAt: TodayClock.date("2026-11-02T07:25"), kind: .strength, source: .pulse, status: .completed,
            title: "Push", durationMinutes: 55, createdAt: start, updatedAt: start))
        let model = fixture.makeModel()
        await model.refresh()
        guard case .done = model.card else {
            Issue.record("Une séance faite était attendue, obtenu \(model.card)")
            return
        }
        let why = try #require(model.why)
        #expect(why.primaryAction == nil)
        #expect(!why.changes.contains { $0.title.hasPrefix("Charges") })
    }

    @Test func whyShowsTheAnswersJustSaved() async throws {
        let fixture = TodayFixture(scenario: .threeNights)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        await model.submitCheckIn()
        let why = try #require(model.why)
        #expect(why.signals.map(\.title) == ["Sommeil : Bon", "Courbatures et douleurs : Légères", "Motivation : Bonne"])
        #expect(why.formula == "Score = 40 % × 75 + 35 % × 75 + 25 % × 75 = 75")
    }

    @Test func whyShowsTheSavedAnswersAfterARefresh() async throws {
        let fixture = TodayFixture(scenario: .threeNights)
        try await fixture.adopt("ppl-3")
        let first = fixture.makeModel()
        await first.refresh()
        first.checkIn.selection = [.sleep: 4, .pain: 2, .motivation: 1]
        await first.submitCheckIn()

        let relaunched = fixture.makeModel()
        await relaunched.refresh()
        let why = try #require(relaunched.why)
        #expect(why.signals.map(\.title) == ["Sommeil : Excellent", "Courbatures et douleurs : Modérées", "Motivation : Faible"])
    }

    @Test func whyDisappearsAndClosesWhenTheScoreIsGone() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        model.openWhy()
        #expect(model.isShowingWhy)

        fixture.clock.set("2026-11-03T03:00")
        await model.refresh()
        #expect(model.why == nil)
        #expect(!model.isShowingWhy)
    }

    @Test func restoringFromWhyChoosesTheOtherSessionAndGoesBack() async throws {
        let fixture = TodayFixture(scenario: .badNight)
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        model.openWhy()

        await model.toggleOriginalSessionFromWhy()
        #expect(model.session?.status == .restored)
        #expect(!model.isShowingWhy)

        model.openWhy()
        await model.toggleOriginalSessionFromWhy()
        #expect(model.session?.status == .adjusted)
        #expect(!model.isShowingWhy)
    }
}
