import Foundation
import PulseDomain
import PulseServices
import Testing

@testable import MixedSessionFeature

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixedCoordinatorTests {
    /// One session at a time: a strength session in progress keeps the mixed day from opening.
    @Test func strengthSessionInProgressPreventsTheStart() {
        let fixture = MixedFeatureFixture(strengthActive: true)
        let coordinator = fixture.coordinator()
        coordinator.prepare(MixedFeatureFixture.launch)
        #expect(coordinator.model == nil)
        #expect(!coordinator.isPresented)
        #expect(coordinator.errorMessage == "Une séance de musculation est en cours.")
    }

    /// A session already going is presented again instead of a new start screen.
    @Test func prepareReopensTheSessionInProgress() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        await model.minimize()
        #expect(!coordinator.isPresented)
        coordinator.prepare(MixedFeatureFixture.launch)
        #expect(coordinator.isPresented)
        #expect(coordinator.model === model)
        #expect(model.phase == .running)
    }

    /// An interrupted session with no live HealthKit workout, too old to resume, is offered; saving it opens the recap of its
    /// completed steps.
    @Test func interruptedSessionIsOfferedThenSavedToItsRecap() async throws {
        let draft = MixedFeatureFixture.interruptedDraft()
        let fixture = MixedFeatureFixture(draft: draft)
        fixture.clock.advance(seconds: 5 * 3_600)
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        #expect(coordinator.recovery?.sessionID == draft.sessionID)

        coordinator.prepare(MixedFeatureFixture.launch)
        #expect(coordinator.errorMessage == "Une séance Hyrox interrompue attend : enregistre-la ou supprime-la d'abord.")

        await coordinator.saveInterrupted()
        #expect(coordinator.recovery == nil)
        let recap = try #require(coordinator.model?.recap)
        #expect(recap.rows.map(\.time) == ["0:50", "0:50"])
        #expect(recap.isStopped == true)
        #expect(coordinator.isPresented)
    }

    /// A recent interrupted session resumes on the running screen, even without a HealthKit workout.
    @Test func aRecentInterruptedSessionResumesWithoutHealth() async throws {
        let draft = MixedFeatureFixture.interruptedDraft()
        let fixture = MixedFeatureFixture(draft: draft)
        fixture.clock.advance(seconds: 600)
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        #expect(coordinator.recovery == nil)
        #expect(coordinator.isPresented)
        #expect(coordinator.current?.draft.sessionID == draft.sessionID)
        #expect(coordinator.model?.phase == .running)
    }
}
