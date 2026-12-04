import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// Le minuteur de repos en plein écran (issue #184) : il s'ouvre pendant un repos, agit sur le même repos que le bandeau, et se
// ferme, en rendant la veille de l'écran, quel que soit le chemin (✕, Passer, −30 s, fin du repos, séance réduite ou finie).

@MainActor @Test func restFullScreenOpensOnlyDuringARestAndClosesOnDemand() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    // Pas de repos : rien ne s'ouvre, rien n'est demandé au téléphone.
    model.openRestFullScreen()
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented.isEmpty)

    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true])

    model.closeRestFullScreen()
    model.closeRestFullScreen()
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
}

@MainActor @Test func restFullScreenButtonsActOnTheBannerRest() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let end = try #require(model.session.rest?.endsAt)
    model.openRestFullScreen()

    await model.restPlus30()
    #expect(model.session.rest?.endsAt == end.addingTimeInterval(30))
    #expect(model.isRestFullScreen)
    await model.restMinus30()
    #expect(model.session.rest?.endsAt == end)
    #expect(model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true])

    await RestBanner.skipRest(on: model)
    #expect(model.session.rest == nil)
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
}

@MainActor @Test func minus30ThatEndsTheRestClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    await model.restPlus30()
    // 30 s avant la fin : −30 s la ramène à maintenant, le repos s'arrête.
    fixture.clock.set("2026-11-02T08:02")
    await RestBanner.restMinus30(on: model)
    #expect(model.session.rest == nil)
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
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
    #expect(fixture.restScreen.presented == [true, false])

    // +30 s après la fin relance le repos : rouvert, il se referme à la nouvelle fin, sans vibrer une deuxième fois.
    await model.restPlus30()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    model.didReachRestEnd()
    #expect(!model.isRestFullScreen)
    #expect(fixture.haptics.restEnded == 1)
    #expect(fixture.restScreen.presented == [true, false, true, false])
}

@MainActor @Test func restFullScreenOpensAutomaticallyWhenTheSettingIsOn() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let sets = model.session.exercises[0].sets.map(\.id)

    // Réglage coupé (par défaut) : valider lance le repos, le bandeau seul le montre.
    await model.tap(set: sets[0])
    #expect(model.session.rest != nil)
    #expect(!model.isRestFullScreen)

    fixture.restScreen.opensAutomatically = true
    fixture.clock.set("2026-11-02T08:03")
    await model.tap(set: sets[1])
    #expect(model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true])

    // Dévalider ne lance pas de repos : rien ne se rouvre.
    model.closeRestFullScreen()
    await model.tap(set: sets[1])
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
}

@MainActor @Test func aRestStoppedElsewhereClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    // « Passer » sur la Live Activity : la séance relue n'a plus de repos.
    let stored = try await fixture.service.apply(.skipRest)
    model.sync(with: stored)
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])
}

@MainActor @Test func minimizingOrEndingTheSessionClosesTheFullScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    coordinator.minimize()
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true, false])

    await coordinator.resume()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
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
