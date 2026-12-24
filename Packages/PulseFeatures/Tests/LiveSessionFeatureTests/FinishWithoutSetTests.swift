import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// « Terminer » with no validated set (issue #205): abandoning is offered in place of the recap, and nothing enters the
// history or Apple Health.

@MainActor
private func savedSessions(_ fixture: LiveFixture) async throws -> [WorkoutSession] {
    try await fixture.workouts.sessions(from: LiveClock.date("2026-11-02T00:00"), to: .distantFuture)
}

@MainActor @Test func finishingWithoutAnyValidatedSetOffersToAbandonInsteadOfTheRecap() async throws {
    let writer = StubWorkoutHealthWriter(access: .authorized)
    let fixture = LiveFixture(healthWriter: writer)
    let live = try await fixture.startedModel()
    fixture.clock.set("2026-11-02T08:20")
    var finished = 0
    let flow = FinishFlowModel(live: live, onFinished: { finished += 1 })
    await flow.finishTapped()
    #expect(flow.confirmation == .nothingValidated)
    #expect(flow.recap == nil && flow.forgotten == nil)

    await flow.confirm()?.value
    #expect(flow.recap == nil)
    #expect(finished == 1)
    #expect(try await savedSessions(fixture).isEmpty)
    #expect(await writer.saved.isEmpty)
    #expect(await fixture.service.current() == nil)
    #expect(await fixture.activity.endCount == 1)
}

@MainActor @Test func continuingAfterTheEmptySessionWarningKeepsTheSession() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let live = try await fixture.startedModel()
    var finished = 0
    let flow = FinishFlowModel(live: live, onFinished: { finished += 1 })
    await flow.finishTapped()
    #expect(flow.confirmation == .nothingValidated)
    flow.cancelConfirmation()
    #expect(flow.confirmation == nil && finished == 0)
    #expect(await fixture.service.current() != nil)
    // One validated set: « Terminer » gets back the confirmation about the remaining sets.
    await live.tap(set: live.session.exercises[0].sets[0].id)
    await flow.finishTapped()
    #expect(flow.confirmation == .unfinished(remaining: 4))
    #expect(!flow.closingForgottenAbandons)
}

@MainActor @Test func aValidatedWarmupIsEnoughToReachTheRecap() async throws {
    let fixture = LiveFixture(healthWriter: StubWorkoutHealthWriter(access: .authorized))
    let live = try await fixture.startedModel(LiveFixture.plankLaunch)
    let sets = live.session.exercises[0].sets
    await live.setType(.warmup, set: sets[0].id)
    await live.tap(set: sets[0].id)
    let flow = FinishFlowModel(live: live, onFinished: {})
    await flow.finishTapped()
    // One validated set is saved, as on abandon: the working set remains.
    #expect(flow.confirmation == .unfinished(remaining: 1))
}

@MainActor @Test func closingAForgottenSessionWithoutAnySetAbandonsIt() async throws {
    let writer = StubWorkoutHealthWriter(access: .authorized)
    let fixture = LiveFixture(healthWriter: writer)
    let live = try await fixture.startedModel()
    fixture.clock.set("2026-11-02T14:00")
    var finished = 0
    let flow = FinishFlowModel(live: live, onFinished: { finished += 1 })
    // When resuming a forgotten session, « Terminer à 08:00 » does not lead to the recap of an empty session.
    flow.offerToClose(at: LiveClock.date("2026-11-02T08:00"))
    // The alert button says what it does: « Abandonner », not « Terminer à 08:00 ».
    #expect(flow.closingForgottenAbandons)
    await flow.chooseEnd(usingSuggestion: true)?.value
    #expect(flow.recap == nil)
    #expect(finished == 1)
    #expect(try await savedSessions(fixture).isEmpty)
    #expect(await writer.saved.isEmpty)
    #expect(await fixture.service.current() == nil)
}

@MainActor @Test func theEmptySessionWarningSaysNothingIsSaved() {
    #expect(FinishFlowModel.nothingValidatedTitle == "Aucune série validée")
    #expect(FinishFlowModel.nothingValidatedMessage == "Sans série validée, rien n'est enregistré.")
}
