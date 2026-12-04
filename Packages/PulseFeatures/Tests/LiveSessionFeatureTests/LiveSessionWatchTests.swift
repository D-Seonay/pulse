import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import PulseWatchLink
import Testing

// La montre et l'écran de séance de l'iPhone (spec V2c, #184, #186). Les commandes de la montre passent par la file du service
// (`applyFromWatch`), avec les mêmes gestes que les boutons de l'écran ; le pont fait ensuite relire la séance à l'écran ouvert
// (`LiveSessionCoordinator.refresh`). Le minuteur en plein écran suit le repos relu, et la fin du repos ne sonne qu'une fois.

/// Une séance démarrée par le coordinateur et son écran présenté, en repos.
@MainActor
private struct PresentedRest {
    let coordinator: LiveSessionCoordinator
    let model: LiveSessionModel
    let rest: LiveRest

    /// Le repos lancé à 08:00:00 par la première série du bench (120 s).
    init(_ fixture: LiveFixture) async throws {
        try await fixture.seedBenchHistory()
        coordinator = fixture.coordinator()
        await coordinator.start(LiveFixture.pushLaunch)
        model = coordinator.model()
        await model.tap(set: model.session.exercises[0].sets[0].id)
        rest = try #require(model.session.rest)
    }
}

@MainActor @Test func watchSkipClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    let resting = try await PresentedRest(fixture)
    let (coordinator, model, rest) = (resting.coordinator, resting.model, resting.rest)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()

    let state = try await fixture.service.applyFromWatch(.skipRest(restStartedAt: rest.startedAt), workout: .none)
    #expect(state?.rest == nil)
    await coordinator.refresh()
    #expect(model.session.rest == nil)
    #expect(!model.isRestFullScreen)
    // La notification de fin de repos est annulée par le service, comme pour « Passer » sur l'iPhone.
    #expect(await fixture.notifier.cancelCount == 1)
    model.restFullScreenDidDisappear()
    #expect(fixture.restScreen.presented == [true, false])
}

@MainActor @Test func watchPlus30KeepsTheFullScreenAndMinus30ToTheEndClosesIt() async throws {
    let fixture = LiveFixture()
    let resting = try await PresentedRest(fixture)
    let (coordinator, model, rest) = (resting.coordinator, resting.model, resting.rest)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()

    _ = try await fixture.service.applyFromWatch(.restPlus30(restStartedAt: rest.startedAt), workout: .none)
    await coordinator.refresh()
    #expect(model.session.rest?.endsAt == rest.endsAt.addingTimeInterval(30))
    #expect(model.isRestFullScreen)

    // 20 s avant la nouvelle fin : −30 s la ramène à maintenant, le repos s'arrête.
    fixture.clock.set(rest.endsAt.addingTimeInterval(10))
    _ = try await fixture.service.applyFromWatch(.restMinus30(restStartedAt: rest.startedAt), workout: .none)
    await coordinator.refresh()
    #expect(model.session.rest == nil)
    #expect(!model.isRestFullScreen)
}

/// Valider à la montre lance le repos sur l'iPhone, sans ouvrir le plein écran : le téléphone peut être dans la poche, et le
/// plein écran le garderait allumé. Le réglage « Repos en plein écran automatiquement » suit les validations de l'iPhone.
@MainActor @Test func watchValidationStartsTheRestWithoutOpeningTheFullScreen() async throws {
    let fixture = LiveFixture()
    fixture.restScreen.opensAutomatically = true
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    let set = model.session.exercises[0].sets[0]

    let command = WatchCommand.validate(setID: set.id, weightKg: set.proposed.weightKg, reps: set.proposed.reps,
                                        durationSeconds: set.proposed.durationSeconds)
    _ = try await fixture.service.applyFromWatch(command, workout: .none)
    await coordinator.refresh()
    #expect(model.session.exercises[0].sets[0].completedAt != nil)
    let rest = try #require(model.session.rest)
    #expect(rest.endsAt == rest.startedAt.addingTimeInterval(120))
    #expect(!model.isRestFullScreen)
    #expect(await fixture.notifier.scheduled.last?.date == rest.endsAt)
}

/// L'écran a vu le repos finir et a sonné ; « Passer » de la montre arrive juste après la fin (sans effet) et fait relire la
/// séance, qui n'a plus le repos. La notification de fin, présentée dans la foulée, doit se taire : un seul son.
@MainActor @Test func aWatchCommandRightAfterTheEndKeepsTheNotificationSilent() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let rest = try #require(model.session.rest)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    fixture.clock.set(rest.endsAt)
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 1)

    fixture.clock.set(rest.endsAt.addingTimeInterval(0.4))
    let state = try await fixture.service.applyFromWatch(.skipRest(restStartedAt: rest.startedAt), workout: .none)
    #expect(state?.rest == nil)
    model.sync(with: try #require(await fixture.service.current()))
    #expect(model.session.rest == nil)

    #expect(model.isWatchingRestEnd(at: rest.endsAt.addingTimeInterval(1)))
    #expect(fixture.sounds.restEnded == 1)
    // Bien plus tard, une autre notification n'a plus rien à voir avec cette fin.
    #expect(!model.isWatchingRestEnd(at: rest.endsAt.addingTimeInterval(30)))
}

/// Sans fin vue par l'écran, un repos effacé par la relecture laisse sonner la notification (l'écran n'a rien joué).
@MainActor @Test func aRestClearedWithoutAnEndSeenLetsTheNotificationSound() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let rest = try #require(model.session.rest)
    fixture.clock.set(rest.endsAt.addingTimeInterval(0.4))
    model.sync(with: try #require(await fixture.service.current()))
    #expect(model.session.rest == nil)
    #expect(!model.isWatchingRestEnd(at: rest.endsAt.addingTimeInterval(1)))
    #expect(fixture.sounds.restEnded == 0)
}
