import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// The rest end sound (#186): it adds to the haptic when the screen sees the rest end, follows the setting, and does not
// play for a past rest, nor on return to the foreground after the end (the notification already rang), nor over VoiceOver.

/// A session started and a rest launched at 08:00:00 by the first bench set (120 s: ends at 08:02:00).
@MainActor
private func modelResting(_ fixture: LiveFixture) async throws -> (LiveSessionModel, LiveRest) {
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    let rest = try #require(model.session.rest)
    return (model, rest)
}

/// The screen sees the last second of the rest go by, then its end.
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

/// The app returns to the foreground just after the end: the screen did not see the last second, the notification rang.
@MainActor @Test func comingBackRightAfterTheEndPlaysNoSecondSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-40))
    model.restCountdown(secondsLeft: 40)
    fixture.clock.set(rest.endsAt.addingTimeInterval(0.3))
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 0)
    // The haptic and the VoiceOver announcement remain.
    #expect(fixture.haptics.restEnded == 1)
    #expect(model.reachedRestEnd == rest.startedAt)
}

/// The screen saw the last second, then the iPhone locked: on return, long after, no late sound.
@MainActor @Test func comingBackLongAfterTheEndPlaysNoLateSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    fixture.clock.set(rest.endsAt.addingTimeInterval(300))
    model.didReachRestEnd()
    #expect(fixture.sounds.restEnded == 0)
}

/// VoiceOver says « Repos terminé » at the same moment: the sound waits for the announcement to end instead of covering it.
@MainActor @Test func restEndSoundWaitsForTheVoiceOverAnnouncement() async throws {
    let fixture = LiveFixture()
    fixture.sounds.voiceOverRunning = true
    let (model, rest) = try await modelResting(fixture)
    watchTheEnd(of: rest, on: model, clock: fixture.clock)
    #expect(fixture.sounds.restEnded == 0)
    #expect(fixture.sounds.restEndedAfterAnnouncement == 1)
    #expect(fixture.haptics.restEnded == 1)
}

/// The setting turned off holds with VoiceOver too.
@MainActor @Test func restEndSoundStaysOffWithVoiceOverWhenTheSettingIsOff() async throws {
    let fixture = LiveFixture()
    fixture.sounds.voiceOverRunning = true
    fixture.soundPreferences.setRestEndSound(false)
    let (model, rest) = try await modelResting(fixture)
    watchTheEnd(of: rest, on: model, clock: fixture.clock)
    #expect(fixture.sounds.restEnded == 0 && fixture.sounds.restEndedAfterAnnouncement == 0)
}

// MARK: Notification in the foreground

/// The screen sees the end live: the notification, arriving at the same time or just after, stays quiet (no double sound).
@MainActor @Test func theScreenWatchingTheEndSilencesTheNotification() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    #expect(!model.isWatchingRestEnd(at: rest.endsAt))
    fixture.clock.set(rest.endsAt.addingTimeInterval(-1))
    model.restCountdown(secondsLeft: 1)
    // The notification before the screen sees the end: it will see it in an instant.
    #expect(model.isWatchingRestEnd(at: rest.endsAt))
    fixture.clock.set(rest.endsAt)
    model.didReachRestEnd()
    // A late notification: the screen has already played the sound.
    #expect(model.isWatchingRestEnd(at: rest.endsAt.addingTimeInterval(3)))
}

/// The screen no longer showed the rest (minimized session, covered): the notification rings.
@MainActor @Test func aScreenThatStoppedWatchingLetsTheNotificationSound() async throws {
    let fixture = LiveFixture()
    let (model, rest) = try await modelResting(fixture)
    fixture.clock.set(rest.endsAt.addingTimeInterval(-40))
    model.restCountdown(secondsLeft: 40)
    #expect(!model.isWatchingRestEnd(at: rest.endsAt))
    // The screen saw the last second, then was not redrawn: the end was not seen.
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

/// The sound respects the silent switch (category `.ambient`, never `.playback`) and lowers the music while it rings.
@Test func restSoundSessionFollowsTheSilentSwitchAndDucksMusic() {
    #expect(RestSoundSession.rest.followsSilentSwitch)
    #expect(RestSoundSession.rest.ducksOthers)
}
