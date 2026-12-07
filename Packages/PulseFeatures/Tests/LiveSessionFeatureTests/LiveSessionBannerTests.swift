import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// La séance que le bandeau « Reprendre la séance » montre (`bannerSession`) reste juste, d'où que vienne la série validée.

@MainActor @Test func theBannerFollowsASetValidatedOnTheSessionScreen() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    let model = coordinator.model()
    await model.tap(set: model.session.exercises[0].sets[0].id)
    coordinator.minimize()
    // La séance du bandeau est celle du modèle ouvert : la série validée et son repos y sont, sans relire le service.
    let banner = try #require(coordinator.bannerSession)
    #expect(banner == model.session)
    #expect(banner.doneWorkingSets == 1)
    #expect(banner.rest != nil)
}

@MainActor @Test func theBannerFollowsASetValidatedFromTheLiveActivity() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let coordinator = fixture.coordinator()
    await coordinator.start(LiveFixture.pushLaunch)
    _ = coordinator.model()
    coordinator.minimize()
    #expect(coordinator.bannerSession?.doneWorkingSets == 0)
    // « Valider » de la Live Activity passe par le service, puis l'app relit la séance (`refresh`).
    let target = try #require(coordinator.bannerSession?.activityValidation)
    _ = try await fixture.service.validateFromActivity(set: target.set)
    await coordinator.refresh()
    let banner = try #require(coordinator.bannerSession)
    #expect(banner.doneWorkingSets == 1)
    #expect(banner.rest != nil)
    #expect(banner == coordinator.current)
}

@MainActor @Test func noBannerSessionWithoutASession() async throws {
    let fixture = LiveFixture()
    let coordinator = fixture.coordinator()
    #expect(coordinator.bannerSession == nil)
    await coordinator.start(LiveFixture.pushLaunch)
    #expect(coordinator.bannerSession == coordinator.current)
    coordinator.didFinish()
    #expect(coordinator.bannerSession == nil)
}
