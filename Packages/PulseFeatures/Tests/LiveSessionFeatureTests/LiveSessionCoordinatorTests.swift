import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

@MainActor @Test func doubleStartPresentsOnce() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    async let first: Void = coordinator.start(LiveFixture.pushLaunch)
    async let second: Void = coordinator.start(LiveFixture.pushLaunch)
    _ = await (first, second)
    #expect(coordinator.isPresented)
    #expect(coordinator.errorMessage == nil)
    let stored = await fixture.service.current()
    #expect(stored != nil)
    #expect(coordinator.current == stored)
    #expect(await fixture.activity.states.count == 1)
}

@MainActor @Test func startingWithASessionInProgressPresentsTheOneInProgress() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let first = try #require(coordinator.current)
    coordinator.isPresented = false
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.isPresented)
    #expect(coordinator.current?.id == first.id)
    #expect(coordinator.errorMessage == nil)
}

@MainActor @Test func startingWhileAnUnseenSessionIsStoredPresentsIt() async throws {
    let fixture = LiveFixture()
    let stored = try await fixture.service.start(LiveFixture.pushLaunch)
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.isPresented)
    #expect(coordinator.current?.id == stored.id)
    #expect(coordinator.errorMessage == nil)
}

@MainActor @Test func aStoredSessionShowsTheResumeBanner() async throws {
    let fixture = LiveFixture()
    let stored = try await fixture.service.start(LiveFixture.pushLaunch)
    let coordinator = fixture.coordinator()
    #expect(coordinator.current == nil)
    await coordinator.refresh()
    #expect(coordinator.current == stored)
    #expect(!coordinator.isPresented)
    await coordinator.resume()
    #expect(coordinator.isPresented)
    #expect(coordinator.model().session == stored)
}

@MainActor @Test func minimizingClosesTheScreenAndKeepsTheSessionForTheBanner() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    let flow = coordinator.finishFlow()
    #expect(flow.canMinimize)
    flow.minimize()
    #expect(!coordinator.isPresented)
    #expect(coordinator.current != nil)
    #expect(await fixture.service.current() != nil)
    await coordinator.resume()
    #expect(coordinator.isPresented)
    #expect(coordinator.model() === model)
    // During a confirmation, the chevron closes nothing.
    flow.abandonTapped()
    flow.minimize()
    #expect(coordinator.isPresented)
}

@MainActor @Test func aFlowWithoutMinimizeCannotBeReduced() async throws {
    let fixture = LiveFixture()
    let live = try await fixture.startedModel()
    let flow = FinishFlowModel(live: live, onFinished: {})
    #expect(!flow.canMinimize)
}

@MainActor @Test func refreshWithoutASessionClearsTheBanner() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:30"))
    await coordinator.refresh()
    #expect(coordinator.current == nil)
    #expect(!coordinator.isPresented)
}

@MainActor @Test func refreshKeepsTheModelAndTakesTheChangesMadeElsewhere() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    #expect(coordinator.model() === model)
    let set = model.session.exercises[0].sets[0].id
    let exercise = model.session.exercises[0].id
    _ = try await fixture.service.apply(.validate(exercise: exercise, set: set))
    await coordinator.refresh()
    #expect(coordinator.model() === model)
    #expect(model.session.exercises[0].sets[0].completedAt != nil)
    #expect(coordinator.current == model.session)
}

@MainActor @Test func abandonFromTheBannerClosesTheSession() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    coordinator.isPresented = false
    await coordinator.abandonFromBanner()
    #expect(coordinator.current == nil)
    #expect(await fixture.service.current() == nil)
    let saved = try await fixture.workouts.sessions(from: .distantPast, to: .distantFuture)
    #expect(saved.contains { $0.status == .abandoned && $0.sets.count == 1 })
    #expect(coordinator.errorMessage == nil)
}

@MainActor @Test func abandonFromTheBannerClosesAForgottenSessionAtItsSuggestedEnd() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    fixture.clock.set("2026-11-02T20:00")
    await coordinator.abandonFromBanner()
    let saved = try await fixture.workouts.sessions(from: .distantPast, to: .distantFuture)
    #expect(saved.first { $0.status == .abandoned }?.endedAt == LiveClock.date("2026-11-02T08:02"))
}

/// A session pushed with the first bench set validated at 08:00 (rest 120 s), set aside, then the clock at `time`.
@MainActor
private func leftOpenSession(_ fixture: LiveFixture, until time: String) async throws -> LiveSessionCoordinator {
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    coordinator.isPresented = false
    fixture.clock.set(time)
    return coordinator
}

/// Spec M4 §16: resuming a session left open more than 3 h first offers to close it at the suggested time.
@MainActor @Test func resumingAForgottenSessionOffersToCloseItAtTheSuggestedEnd() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    await coordinator.resume()
    #expect(coordinator.isPresented)
    let flow = coordinator.finishFlow()
    let prompt = try #require(flow.forgotten)
    #expect(prompt.suggestedEnd == LiveClock.date("2026-11-02T08:02") && prompt.isOnResume)
    await flow.chooseEnd(usingSuggestion: true)?.value
    #expect(flow.forgotten == nil)
    #expect(flow.recap?.recap?.endedAt == LiveClock.date("2026-11-02T08:02"))
}

@MainActor @Test func continuingAForgottenSessionKeepsItOpen() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    await coordinator.resume()
    coordinator.finishFlow().cancelForgotten()
    #expect(coordinator.finishFlow().forgotten == nil && coordinator.finishFlow().recap == nil)
    #expect(coordinator.isPresented && coordinator.current != nil)
    #expect(await fixture.service.current() != nil)
}

@MainActor @Test func resumingWithinThreeHoursOpensTheSessionDirectly() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-02T10:30")
    await coordinator.resume()
    #expect(coordinator.isPresented)
    #expect(coordinator.finishFlow().forgotten == nil)
}

@MainActor @Test func presentingAForgottenSessionOffersToCloseIt() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.isPresented)
    #expect(coordinator.finishFlow().forgotten?.suggestedEnd == LiveClock.date("2026-11-02T08:02"))
    // A saved session that this coordinator has not shown yet: same alert.
    let unseen = fixture.coordinator()
    await unseen.start(LiveFixture.plankLaunch)
    #expect(unseen.isPresented)
    #expect(unseen.finishFlow().forgotten?.suggestedEnd == LiveClock.date("2026-11-02T08:02"))
}

/// Spec M4 §16: coming back to the foreground on a session screen left open is a resume.
@MainActor @Test func returningToTheOpenScreenOffersToCloseAForgottenSessionOnce() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    coordinator.isPresented = true
    await coordinator.refresh()
    let flow = coordinator.finishFlow()
    let prompt = try #require(flow.forgotten)
    #expect(prompt.suggestedEnd == LiveClock.date("2026-11-02T08:02") && prompt.isOnResume)
    await coordinator.refresh()
    #expect(flow.forgotten == prompt)
    await flow.chooseEnd(usingSuggestion: true)?.value
    #expect(flow.recap?.recap?.endedAt == LiveClock.date("2026-11-02T08:02"))
}

@MainActor @Test func continuingIsNotAskedAgainUntilANewGap() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    coordinator.isPresented = true
    await coordinator.refresh()
    let flow = coordinator.finishFlow()
    flow.cancelForgotten()
    // Neither the next return to the foreground nor a resume from the banner raises it again.
    fixture.clock.set("2026-11-03T07:40")
    await coordinator.refresh()
    #expect(flow.forgotten == nil)
    coordinator.isPresented = false
    await coordinator.resume()
    #expect(flow.forgotten == nil && coordinator.isPresented)
    // A set validated at 07:45 (rest 120 s), then more than 3 h with nothing: the question comes back.
    fixture.clock.set("2026-11-03T07:45")
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[1].id)
    fixture.clock.set("2026-11-03T11:00")
    await coordinator.refresh()
    #expect(flow.forgotten?.suggestedEnd == LiveClock.date("2026-11-03T07:47"))
}

/// « Continuer » at 07:30, then nothing: a new lapse of more than 3 h after the answer raises the question again, once.
@MainActor @Test func aSecondForgottenGapAfterContinuingAsksAgain() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    coordinator.isPresented = true
    await coordinator.refresh()
    let flow = coordinator.finishFlow()
    flow.cancelForgotten()
    fixture.clock.set("2026-11-03T10:30")
    await coordinator.refresh()
    #expect(flow.forgotten == nil, "3 h pile après la réponse : pas encore")
    fixture.clock.set("2026-11-03T10:31")
    await coordinator.refresh()
    let prompt = try #require(flow.forgotten)
    #expect(prompt.suggestedEnd == LiveClock.date("2026-11-02T08:02") && prompt.isOnResume)
    flow.cancelForgotten()
    await coordinator.refresh()
    #expect(flow.forgotten == nil, "La seconde réponse vaut à son tour 3 h")
}

@MainActor @Test func returningToTheTabsDoesNotAsk() async throws {
    let fixture = LiveFixture()
    let coordinator = try await leftOpenSession(fixture, until: "2026-11-03T07:30")
    await coordinator.refresh()
    #expect(!coordinator.isPresented)
    #expect(coordinator.finishFlow().forgotten == nil)
}

@MainActor @Test func didFinishDropsTheSessionAndItsModel() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:30"))
    coordinator.didFinish()
    #expect(coordinator.current == nil)
    #expect(!coordinator.isPresented)
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.model() !== model)
    #expect(coordinator.model().session.title == "Gainage")
}

@MainActor @Test func notificationsAreRequestedOncePerLaunch() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:30"))
    coordinator.didFinish()
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(await fixture.authorizer.requestCount == 1)
    #expect(coordinator.notice == nil)
}

@MainActor @Test func deniedNotificationsAreSaidOnce() async throws {
    let fixture = LiveFixture(notificationsGranted: false)
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    #expect(coordinator.notice == "Notifications désactivées : la fin du repos ne sonnera pas écran verrouillé. "
        + "Tu peux les activer dans Réglages.")
    #expect(coordinator.isPresented)
    coordinator.dismissNotice()
    #expect(coordinator.notice == nil)
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:30"))
    coordinator.didFinish()
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.notice == nil)
    #expect(await fixture.authorizer.requestCount == 1)
}

@MainActor @Test func deniedNotificationsAreNotSaidAgainAfterARelaunch() async throws {
    let fixture = LiveFixture(notificationsGranted: false)
    let first = fixture.coordinator()
    await first.start(LiveFixture.pushLaunch)
    #expect(first.notice != nil)
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:30"))
    // A new coordinator on the same preferences: the app relaunched. Permission is asked again, the notice does not come back.
    let relaunched = fixture.coordinator()
    await relaunched.start(LiveFixture.plankLaunch)
    #expect(relaunched.isPresented)
    #expect(relaunched.notice == nil)
    #expect(await fixture.authorizer.requestCount == 2)
}

@MainActor @Test func noNoticeWhileTheRestEndNotificationIsOff() async throws {
    let fixture = LiveFixture(notificationsGranted: false)
    let profiles = fixture.environment.train.profiles
    try await profiles.save(UserProfile(restTimerNotificationEnabled: false, createdAt: fixture.clock.now,
                                        updatedAt: fixture.clock.now))
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    // « Fin de repos » is turned off in Pulse: nothing would ring anyway, so no request and no notice.
    #expect(coordinator.isPresented)
    #expect(coordinator.notice == nil)
    #expect(await fixture.authorizer.requestCount == 0)
    #expect(!fixture.environment.once.hasHappened(.notificationsDisabledNotice))
    // The setting turned back on, the next session asks and notifies, once.
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:30"))
    coordinator.didFinish()
    _ = try await profiles.update { $0.restTimerNotificationEnabled = true }
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.notice != nil)
    #expect(await fixture.authorizer.requestCount == 1)
    #expect(fixture.environment.once.hasHappened(.notificationsDisabledNotice))
}

@MainActor @Test func presentingAnExistingSessionNeitherAsksNorWarnsAboutNotifications() async throws {
    let fixture = LiveFixture(notificationsGranted: false)
    _ = try await fixture.service.start(LiveFixture.pushLaunch)
    let coordinator = fixture.coordinator()
    await coordinator.refresh()
    await coordinator.start(LiveFixture.plankLaunch)
    #expect(coordinator.isPresented)
    #expect(coordinator.notice == nil)
    #expect(await fixture.authorizer.requestCount == 0)
    let unseen = fixture.coordinator()
    await unseen.start(LiveFixture.plankLaunch)
    #expect(unseen.isPresented)
    #expect(unseen.notice == nil)
    #expect(await fixture.authorizer.requestCount == 0)
}

@MainActor @Test func theFirstFreshStartAfterAnExistingOneStillAsks() async throws {
    let fixture = LiveFixture(notificationsGranted: false)
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    #expect(coordinator.notice != nil)
    #expect(await fixture.authorizer.requestCount == 1)
}

/// A snapshot that cannot be saved: no session starts.
private actor SaveFailingStore: ActiveSessionStore {
    struct Failure: Error {}

    func load() async throws -> ActiveSessionSnapshot? { nil }
    func save(_ snapshot: ActiveSessionSnapshot) async throws { throw Failure() }
    func clear() async throws {}
}

@MainActor @Test func aFailedStartShowsAnErrorUntilDismissed() async {
    let fixture = LiveFixture(store: SaveFailingStore())
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    #expect(coordinator.errorMessage != nil)
    #expect(!coordinator.isPresented && coordinator.current == nil)
    coordinator.dismissError()
    #expect(coordinator.errorMessage == nil)
}
