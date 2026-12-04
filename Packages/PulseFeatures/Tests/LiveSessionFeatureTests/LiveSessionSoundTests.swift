import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// Le son de fin de repos (#186) : il s'ajoute à la vibration quand l'écran voit le repos finir, suit le réglage, ne part ni
// pour un repos passé, ni au retour au premier plan après la fin (la notification a déjà sonné), ni par-dessus VoiceOver.

/// Une séance démarrée et un repos lancé à 08:00:00 par la première série du bench (120 s : fin à 08:02:00).
@MainActor
private func modelResting(_ fixture: LiveFixture) async throws -> (LiveSessionModel, LiveRest) {
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let rest = try #require(model.session.rest)
    return (model, rest)
}

/// L'écran voit passer la dernière seconde du repos, puis sa fin.
@MainActor
private func watchTheEnd(of rest: LiveRest, on model: LiveSessionModel, clock: MutableClock) {
    clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    clock.set(rest.endsAt)
    model.didReachRestEnd()
}

@MainActor @Test func restEndPlaysTheSoundOnceWithTheVibration() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    watchTheEnd(of: rest, on: model, clock: fixture.clock)
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 1)
    #expect(fixture.haptics.restEnded == 1)
}

@MainActor @Test func restEndStaysSilentWhenTheSettingIsOff() async throws {
    let fixture = LiveFixture()
    fixture.soundPreferences.setRestEndSound(false)
    let (model, rest) = try await modelResting(fixture)
    watchTheEnd(of: rest, on: model, clock: fixture.clock)
    #expect(fixture.sounds.restEnded == 0)
    #expect(fixture.haptics.restEnded == 1)
}

@MainActor @Test func skippingTheRestPlaysNoEndSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    await model.skipRest()
    fixture.clock.set(rest.endsAt)
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 0)
}

/// L'app revient au premier plan juste après la fin : l'écran n'a pas vu la dernière seconde, la notification a sonné.
@MainActor @Test func comingBackRightAfterTheEndPlaysNoSecondSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-40))
    model.restCountdown(secondsLeft: 40)
    fixture.clock.set(rest.endsAt.addingTimeInterval(0.3))
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 0)
    // La vibration et l'annonce VoiceOver restent.
    #expect(fixture.haptics.restEnded == 1)
    #expect(model.reachedRestEnd == rest.startedAt)
}

/// L'écran a vu la dernière seconde, puis l'iPhone s'est verrouillé : au retour, longtemps après, pas de son en retard.
@MainActor @Test func comingBackLongAfterTheEndPlaysNoLateSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    fixture.clock.set(rest.endsAt.addingTimeInterval(300))
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 0)
}

/// VoiceOver dit « Repos terminé » au même instant : le son attend la fin de l'annonce au lieu de la couvrir.
@MainActor @Test func restEndSoundWaitsForTheVoiceOverAnnouncement() async throws {
    let fixture = LiveFixture()
    fixture.sounds.voiceOverRunning = true
    let (model, rest) = try await modelResting(fixture)
    watchTheEnd(of: rest, on: model, clock: fixture.clock)
    #expect(fixture.sounds.restEnded == 0)
    #expect(fixture.sounds.restEndedAfterAnnouncement == 1)
    #expect(fixture.haptics.restEnded == 1)
}

/// Le réglage coupé vaut aussi avec VoiceOver.
@MainActor @Test func restEndSoundStaysOffWithVoiceOverWhenTheSettingIsOff() async throws {
    let fixture = LiveFixture()
    fixture.sounds.voiceOverRunning = true
    fixture.soundPreferences.setRestEndSound(false)
    let (model, rest) = try await modelResting(fixture)
    watchTheEnd(of: rest, on: model, clock: fixture.clock)
    #expect(fixture.sounds.restEnded == 0 && fixture.sounds.restEndedAfterAnnouncement == 0)
}

// MARK: Notification au premier plan

/// L'écran voit la fin en direct : la notification, qui arrive au même moment ou un peu après, se tait (pas de son en double).
@MainActor @Test func theScreenWatchingTheEndSilencesTheNotification() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    #expect(!model.isWatchingRestEnd(at: rest.endsAt))
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    // La notification avant que l'écran ne voie la fin : il la verra dans l'instant.
    #expect(model.isWatchingRestEnd(at: rest.endsAt))
    fixture.clock.set(rest.endsAt)
    model.didReachRestEnd()
    // Une notification en retard : l'écran a déjà joué le son.
    #expect(model.isWatchingRestEnd(at: rest.endsAt.addingTimeInterval(3)))
}

/// L'écran n'affichait plus le repos (séance réduite, recouverte) : la notification sonne.
@MainActor @Test func aScreenThatStoppedWatchingLetsTheNotificationSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-40))
    model.restCountdown(secondsLeft: 40)
    #expect(!model.isWatchingRestEnd(at: rest.endsAt))
    // L'écran a vu la dernière seconde, puis ne s'est plus redessiné : la fin n'a pas été vue.
    model.restCountdown(secondsLeft: 1)
    #expect(!model.isWatchingRestEnd(at: rest.endsAt))
}

@MainActor @Test func theNotificationSoundsWhenTheSessionScreenIsMinimized() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let rest = try #require(model.session.rest)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    #expect(coordinator.isWatchingRestEnd(at: rest.endsAt))
    coordinator.minimize()
    #expect(!coordinator.isWatchingRestEnd(at: rest.endsAt))
    #expect(!fixture.coordinator().isWatchingRestEnd(at: rest.endsAt))
}

@MainActor @Test func countdownBeepsOnlyWhenTheOptionIsOn() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    for second in [3, 2, 1] { model.restCountdown(secondsLeft: second) }
    #expect(fixture.sounds.tick == 0)
    #expect(fixture.haptics.tick == 3)

    fixture.soundPreferences.setCountdownBeeps(true)
    fixture.clock.set(rest.endsAt)
    model.didReachRestEnd()
    fixture.clock.set(rest.endsAt.addingTimeInterval(60))
    await model.tap(set: model.session.exercises[0].sets[1].id)
    for second in [4, 3, 3, 2, 1, 0] { model.restCountdown(secondsLeft: second) }
    #expect(fixture.sounds.tick == 3)
}

/// Le son respecte le bouton silencieux (catégorie `.ambient`, jamais `.playback`) et baisse la musique le temps de sonner.
@Test func restSoundSessionFollowsTheSilentSwitchAndDucksMusic() {
    #expect(RestSoundSession.rest.followsSilentSwitch)
    #expect(RestSoundSession.rest.ducksOthers)
}
