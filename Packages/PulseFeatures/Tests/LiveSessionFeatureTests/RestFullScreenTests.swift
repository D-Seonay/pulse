import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// The full-screen rest timer (issue #184). The model holds the opening request (`isRestFullScreen`); the screen wake lock
// and the orientation follow the full screen's life on screen (`restFullScreenDidAppear`, `restFullScreenDidDisappear`,
// called by the view), so that a full screen never shown changes nothing and a full screen left shown keeps them.

@MainActor @Test func restFullScreenOpensOnlyDuringARestAndClosesOnDemand() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    // No rest: nothing opens.
    model.openRestFullScreen()
    #expect(!model.isRestFullScreen)

    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    // The request alone does not touch the phone: it is the full screen appearing.
    #expect(fixture.restScreen.presented.isEmpty)
    model.restFullScreenDidAppear()
    model.restFullScreenDidAppear()
    #expect(fixture.restScreen.presented == [true])

    model.closeRestFullScreen()
    #expect(!model.isRestFullScreen)
    // Still on screen while it closes: the screen stays on until it disappears.
    #expect(fixture.restScreen.presented == [true])
    model.restFullScreenDidDisappear()
    model.restFullScreenDidDisappear()
    #expect(fixture.restScreen.presented == [true, false])
}

@MainActor @Test func restFullScreenRefusesToOpenInTheLastSecond() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let end = try #require(model.session.rest?.endsAt)
    // Half a second before the end: the rest would end during the opening animation.
    fixture.clock.advance(by: end.timeIntervalSince(fixture.clock.now) - 0.5)
    model.openRestFullScreen()
    #expect(!model.isRestFullScreen)
    fixture.clock.advance(by: -1)
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
}

@MainActor @Test func aCoverThatNeverAppearedChangesNothingAndTheRingReopensIt() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    fixture.restScreen.opensAutomatically = true
    // The automatic opening fires while another presentation starts: the full screen is not shown.
    await model.tap(set: model.session.exercises[0].sets[0].id)
    #expect(model.isRestFullScreen)
    #expect(fixture.restScreen.presented.isEmpty)

    // During the opening animation, a tap on the ring does nothing.
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    #expect(model.restFullScreenReopen == nil)

    // One second later, still nothing shown: the ring drops the lost request and makes it again on the next turn.
    fixture.clock.advance(by: 1)
    model.openRestFullScreen()
    #expect(!model.isRestFullScreen)
    await model.restFullScreenReopen?.value
    #expect(model.isRestFullScreen)
    #expect(fixture.restScreen.presented.isEmpty)

    model.restFullScreenDidAppear()
    #expect(fixture.restScreen.presented == [true])
}

@MainActor @Test func aCoverStillShownAfterTheRestEndKeepsTheScreenAwakeUntilItGoes() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()
    // The end of the rest falls during the animation: the request drops back, the full screen is still there.
    model.didReachRestEnd()
    #expect(fixture.haptics.restEnded == 1)
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true])
    // It leaves (✕, drag or closing by the view): the wake lock returns, and the next opening works.
    model.restFullScreenDidDisappear()
    #expect(fixture.restScreen.presented == [true, false])
    await model.restPlus30()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
}

@MainActor @Test func aCoverDismissedWithoutTheModelResetsTheRequest() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()
    // Closed by `dismiss()` without going through the model: the disappearance resets the request to false.
    model.restFullScreenDidDisappear()
    #expect(!model.isRestFullScreen)
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
}

@MainActor @Test func restFullScreenButtonsActOnTheBannerRest() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let end = try #require(model.session.rest?.endsAt)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()

    await model.restPlus30()
    #expect(model.session.rest?.endsAt == end.addingTimeInterval(30))
    #expect(model.isRestFullScreen)
    await model.restMinus30()
    #expect(model.session.rest?.endsAt == end)
    #expect(model.isRestFullScreen)

    await RestBanner.skipRest(on: model)
    #expect(model.session.rest == nil)
    #expect(!model.isRestFullScreen)
}

@MainActor @Test func minus30ThatEndsTheRestClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    await model.restPlus30()
    // 30 s before the end: −30 s brings it back to now, the rest stops.
    fixture.clock.set("2026-11-02T08:02")
    await RestBanner.restMinus30(on: model)
    #expect(model.session.rest == nil)
    #expect(!model.isRestFullScreen)
}

@MainActor @Test func restEndClosesTheFullScreenAfterTheHaptic() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.didReachRestEnd()
    #expect(fixture.haptics.restEnded == 1)
    #expect(!model.isRestFullScreen)

    // +30 s after the end restarts the rest: reopened, it closes again at the new end, without vibrating a second time.
    await model.restPlus30()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    model.didReachRestEnd()
    #expect(!model.isRestFullScreen)
    #expect(fixture.haptics.restEnded == 1)
}

@MainActor @Test func restFullScreenOpensAutomaticallyWhenTheSettingIsOn() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let sets = model.session.exercises[0].sets.map(\.id)

    // Setting off (default): validating starts the rest, the banner alone shows it.
    await model.tap(set: sets[0])
    #expect(model.session.rest != nil)
    #expect(!model.isRestFullScreen)

    fixture.restScreen.opensAutomatically = true
    fixture.clock.set("2026-11-02T08:03")
    await model.tap(set: sets[1])
    #expect(model.isRestFullScreen)

    // Unvalidating does not start a rest: nothing reopens.
    model.closeRestFullScreen()
    await model.tap(set: sets[1])
    #expect(!model.isRestFullScreen)
}

@MainActor @Test func aRestStoppedElsewhereClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    // « Passer » on the Live Activity: the session read again has no rest.
    let stored = try await fixture.service.apply(.skipRest)
    model.sync(with: stored)
    #expect(!model.isRestFullScreen)
}

@MainActor @Test func minimizingOrEndingTheSessionClosesTheFullScreenAndWakesTheScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()
    // The session screen leaves with the full screen: the wake lock returns without waiting for the view to disappear.
    coordinator.minimize()
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
    model.restFullScreenDidDisappear()
    #expect(fixture.restScreen.presented == [true, false])

    await coordinator.resume()
    model.openRestFullScreen()
    model.restFullScreenDidAppear()
    await coordinator.abandonFromBanner()
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false, true, false])
}

@MainActor @Test func aSessionFinishedElsewhereClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.restFullScreenDidAppear()
    _ = try await fixture.service.abandon(endedAt: LiveClock.date("2026-11-02T08:05"))
    await coordinator.refresh()
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
}

@Test func restFullScreenIdentifiersAreStable() {
    #expect(LiveSessionIdentifiers.restRing == "live.rest.ring")
    #expect(LiveSessionIdentifiers.restExpand == "live.rest.expand")
    #expect(LiveSessionIdentifiers.restFullScreen == "live.restFull")
    #expect(LiveSessionIdentifiers.restFullScreenClose == "live.restFull.close")
    #expect(LiveSessionIdentifiers.restFullScreenSkip == "live.restFull.skip")
}
