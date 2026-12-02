import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// La question du lendemain d'une séance manquée : faire celle d'hier ou garder celle du jour. PPL 6 : Push le lundi, Pull le
/// mardi, Legs 2 le samedi, repos le dimanche ; mardi 3 novembre, rien n'a été enregistré lundi.
@MainActor
struct TodayModelCatchUpTests {
    /// Le programme existe depuis le mois d'octobre : les jours manqués de novembre se rattrapent.
    private static let adoptedAt = TodayClock.date("2026-10-01T08:00")

    private func strengthTitle(_ model: TodayModel) -> String? {
        if case .strength(let card) = model.card { return card.title }
        return nil
    }

    private func missedMonday() async throws -> (TodayFixture, TodayModel) {
        let fixture = TodayFixture(scenario: .goodNight, at: "2026-11-03T08:00")
        try await fixture.adopt("ppl-6", since: Self.adoptedAt)
        let model = fixture.makeModel()
        await model.refresh()
        return (fixture, model)
    }

    @Test func promptsOnTheDayAfterAMissedSession() async throws {
        let (_, model) = try await missedMonday()
        let prompt = try #require(model.catchUpPrompt)
        #expect(prompt.message == "Séance d'hier manquée : Push.")
        #expect(prompt.acceptButton == "Faire Push")
        #expect(prompt.keepButton == "Garder Pull")
    }

    @Test func restDayKeepsTheRest() async throws {
        let fixture = TodayFixture(scenario: .goodNight, at: "2026-11-08T08:00")
        try await fixture.adopt("ppl-6", since: Self.adoptedAt)
        let model = fixture.makeModel()
        await model.refresh()
        let prompt = try #require(model.catchUpPrompt)
        #expect(prompt.message == "Séance d'hier manquée : Legs 2.")
        #expect(prompt.keepButton == "Garder le repos")
    }

    @Test func acceptingSwapsTodaysCard() async throws {
        let (_, model) = try await missedMonday()
        await model.acceptCatchUp()
        #expect(model.catchUpPrompt == nil)
        #expect(model.catchUpError == nil)
        #expect(strengthTitle(model) == "Push")
        await model.refresh()
        #expect(model.catchUpPrompt == nil)
        #expect(strengthTitle(model) == "Push")
    }

    @Test func keepingHidesThePromptForGood() async throws {
        let (fixture, model) = try await missedMonday()
        model.keepPlannedSession()
        #expect(model.catchUpPrompt == nil)
        await model.refresh()
        #expect(model.catchUpPrompt == nil)
        let other = fixture.makeModel()
        await other.refresh()
        #expect(other.catchUpPrompt == nil)
        #expect(strengthTitle(other) == "Pull")
    }

    @Test func noPromptWhileASessionIsInProgress() async throws {
        let (fixture, model) = try await missedMonday()
        let launch = try #require(model.sessionLaunch(startsOriginal: false))
        _ = try await fixture.liveSession.start(launch)
        await model.refresh()
        #expect(model.card == .inProgress(title: "Pull"))
        #expect(model.catchUpPrompt == nil)
    }

    @Test func noPromptWithoutPlanning() async throws {
        let fixture = TodayFixture(scenario: .goodNight, at: "2026-11-03T08:00")
        try await fixture.adopt("ppl-6", since: Self.adoptedAt)
        var environment = fixture.environment
        environment.planning = nil
        let model = TodayModel(environment: environment)
        await model.refresh()
        #expect(model.catchUpPrompt == nil)
    }

    /// Un « Faire » touché pendant une lecture en cours attend la lecture, puis relit : la carte montre la séance rattrapée.
    @Test func acceptingDuringARefreshStillSwapsTheCard() async throws {
        let (_, model) = try await missedMonday()
        let running = Task { await model.refresh() }
        await Task.yield()
        #expect(model.isLoading)
        await model.acceptCatchUp()
        await running.value
        #expect(model.catchUpPrompt == nil)
        #expect(strengthTitle(model) == "Push")
    }

    @Test func aSecondAcceptWhileCatchingUpIsANoOp() async throws {
        let (_, model) = try await missedMonday()
        async let first = model.acceptCatchUp()
        async let second = model.acceptCatchUp()
        _ = await (first, second)
        #expect(model.catchUpError == nil)
        #expect(!model.isCatchingUp)
        #expect(strengthTitle(model) == "Push")
    }

    @Test func theErrorDoesNotOutliveItsOffer() async throws {
        let (fixture, model) = try await missedMonday()
        // L'écriture échoue : la séance du jour est déjà validée entre-temps, la question reste avec son erreur.
        model.catchUpError = "Erreur"
        let missedDate = model.catchUpOffer?.missedDate
        fixture.clock.set("2026-11-04T08:00")
        await model.refresh()
        #expect(model.catchUpOffer?.missedDate != missedDate)
        #expect(model.catchUpError == nil)
    }

    /// L'écriture échoue : la séance du jour est validée après la lecture de l'offre ; la question reste, avec son erreur.
    @Test func aFailedCatchUpKeepsTheOfferAndShowsTheError() async throws {
        let (fixture, model) = try await missedMonday()
        let offer = try #require(model.catchUpOffer)
        let start = TodayClock.date("2026-11-03T07:00")
        try await fixture.workouts.save(WorkoutSession(
            startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse, status: .completed,
            title: "Pull", durationMinutes: 60, createdAt: start, updatedAt: start))
        let accepted = await model.acceptCatchUp()
        #expect(!accepted)
        #expect(model.catchUpError != nil)
        #expect(model.catchUpOffer == offer)
        #expect(!model.isCatchingUp)
    }

    @Test func aSuccessfulCatchUpReportsIt() async throws {
        let (_, model) = try await missedMonday()
        #expect(await model.acceptCatchUp())
    }

    @Test func aRestDayHasItsOwnHint() async throws {
        let fixture = TodayFixture(scenario: .goodNight, at: "2026-11-08T08:00")
        try await fixture.adopt("ppl-6", since: Self.adoptedAt)
        let model = fixture.makeModel()
        await model.refresh()
        let rest = try #require(model.catchUpPrompt)
        #expect(rest.acceptHint == "Place la séance d'hier aujourd'hui ; elle passe rattrapée dans le Planning")
        let (_, other) = try await missedMonday()
        let session = try #require(other.catchUpPrompt)
        #expect(session.acceptHint == "Remplace la séance du jour ; celle d'hier passe rattrapée dans le Planning")
    }
}
