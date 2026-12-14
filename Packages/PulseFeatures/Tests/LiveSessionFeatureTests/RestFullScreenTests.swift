import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// Le minuteur de repos en plein écran (issue #184). Le modèle tient la demande d'ouverture (`isRestFullScreen`) ; la veille de
// l'écran et l'orientation suivent la vie du plein écran à l'écran (`restFullScreenDidAppear`, `restFullScreenDidDisappear`,
// appelés par la vue), pour qu'un plein écran jamais affiché ne change rien et qu'un plein écran resté affiché les garde.

@MainActor @Test func restFullScreenOpensOnlyDuringARestAndClosesOnDemand() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    // Pas de repos : rien ne s'ouvre.
    model.openRestFullScreen()
    #expect(!model.isRestFullScreen)

    await model.tap(set: model.session.exercises[0].sets[0].id)
    model.openRestFullScreen()
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    // La demande seule ne touche pas au téléphone : c'est l'apparition du plein écran.
    #expect(fixture.restScreen.presented.isEmpty)
    model.restFullScreenDidAppear()
    model.restFullScreenDidAppear()
    #expect(fixture.restScreen.presented == [true])

    model.closeRestFullScreen()
    #expect(!model.isRestFullScreen)
    // Encore à l'écran pendant qu'il se ferme : l'écran reste allumé jusqu'à sa disparition.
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
    // Une demi-seconde avant la fin : le repos finirait pendant l'animation d'ouverture.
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
    // L'ouverture automatique part pendant qu'une autre présentation commence : le plein écran ne s'affiche pas.
    await model.tap(set: model.session.exercises[0].sets[0].id)
    #expect(model.isRestFullScreen)
    #expect(fixture.restScreen.presented.isEmpty)

    // Pendant l'animation d'ouverture, un toucher de l'anneau ne fait rien.
    model.openRestFullScreen()
    #expect(model.isRestFullScreen)
    #expect(model.restFullScreenReopen == nil)

    // Une seconde plus tard, toujours rien d'affiché : l'anneau retire la demande perdue et la refait au tour suivant.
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
    // La fin du repos tombe pendant l'animation : la demande retombe, le plein écran est encore là.
    model.didReachRestEnd()
    #expect(fixture.haptics.restEnded == 1)
    #expect(!model.isRestFullScreen)
    #expect(fixture.restScreen.presented == [true])
    // Il part (✕, glissement ou fermeture par la vue) : la veille revient, et l'ouverture suivante marche.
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
    // Fermé par `dismiss()` sans passer par le modèle : la disparition remet la demande à faux.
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
    // 30 s avant la fin : −30 s la ramène à maintenant, le repos s'arrête.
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

    // +30 s après la fin relance le repos : rouvert, il se referme à la nouvelle fin, sans vibrer une deuxième fois.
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

    // Réglage coupé (par défaut) : valider lance le repos, le bandeau seul le montre.
    await model.tap(set: sets[0])
    #expect(model.session.rest != nil)
    #expect(!model.isRestFullScreen)

    fixture.restScreen.opensAutomatically = true
    fixture.clock.set("2026-11-02T08:03")
    await model.tap(set: sets[1])
    #expect(model.isRestFullScreen)

    // Dévalider ne lance pas de repos : rien ne se rouvre.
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
    // « Passer » sur la Live Activity : la séance relue n'a plus de repos.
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
    // L'écran de séance part avec le plein écran : la veille revient sans attendre la disparition de la vue.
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
