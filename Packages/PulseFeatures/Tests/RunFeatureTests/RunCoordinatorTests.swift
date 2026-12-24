import Foundation
import PulseDomain
import PulseServices
@testable import RunFeature
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RunCoordinatorTests {
    @Test func refusesWhileStrengthSessionIsActive() {
        let fixture = RunFeatureFixture(strengthActive: true)
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        #expect(!coordinator.isPresented)
        #expect(coordinator.errorMessage == "Une séance de musculation est en cours.")
    }

    @Test func prepareOpensTheStartScreen() {
        let fixture = RunFeatureFixture()
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        #expect(coordinator.isPresented)
        #expect(coordinator.errorMessage == nil)
        #expect(coordinator.model() === coordinator.model())
        #expect(coordinator.model().phase == .start(.free()))
    }

    @Test func refreshPresentsAReattachedRun() async throws {
        let draft = RunFeatureFixture.interruptedDraft()
        let fixture = RunFeatureFixture(recorder: StubRunWorkoutRecorder(recoverable: true), draft: draft)
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        #expect(coordinator.isPresented)
        #expect(coordinator.recovery == nil)
        #expect(coordinator.current?.sessionID == draft.sessionID)
        #expect(coordinator.model().phase == .running)
    }

    @Test func refreshOffersAnInterruptedRun() async throws {
        let draft = RunFeatureFixture.interruptedDraft()
        let fixture = RunFeatureFixture(draft: draft)
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        #expect(!coordinator.isPresented)
        #expect(coordinator.current == nil)
        let offer = try #require(coordinator.recovery)
        #expect(offer.sessionID == draft.sessionID)
        #expect(!offer.isStillRecording)

        // « Enregistrer » saves the interrupted run and opens its recap.
        await coordinator.saveInterruptedRun()
        #expect(coordinator.recovery == nil)
        #expect(coordinator.isPresented)
        #expect(coordinator.model().recap?.data.session.id == draft.sessionID)
    }

    /// A save that fails keeps the offer, so the alert comes back, and says so.
    @Test func failedInterruptedSaveKeepsTheOffer() async throws {
        let fixture = RunFeatureFixture(draft: RunFeatureFixture.interruptedDraft())
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        let offer = try #require(coordinator.recovery)
        // The draft disappeared between the alert and « Enregistrer »: the service has nothing to save.
        try await fixture.drafts.clear()
        await coordinator.saveInterruptedRun()
        #expect(coordinator.recovery == offer)
        #expect(coordinator.errorMessage == "Pulse n'a pas pu enregistrer la course interrompue.")
        #expect(!coordinator.isPresented)
    }

    @Test func discardingAnInterruptedRunKeepsNothing() async throws {
        let fixture = RunFeatureFixture(draft: RunFeatureFixture.interruptedDraft())
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        await coordinator.discardInterruptedRun()
        #expect(coordinator.recovery == nil)
        #expect(!coordinator.isPresented)
        #expect(try await fixture.drafts.load() == nil)
    }

    @Test func refreshExposesForgottenEnd() async throws {
        let fixture = RunFeatureFixture()
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        await coordinator.model().start()
        await coordinator.refresh()
        #expect(coordinator.forgottenEnd == nil)

        // With no retained point at all (approximate location, no signal), nothing says the run was forgotten: the alert
        // used to offer finishing at the start, about 0 min, while the runner was running. No more alert.
        fixture.clock.advance(minutes: 31)
        await coordinator.refresh()
        #expect(coordinator.forgottenEnd == nil)

        // One retained point, then 31 min without moving: the alert offers to finish at that point.
        let fix = try await pushFix(fixture)
        fixture.clock.advance(minutes: 31)
        await coordinator.refresh()
        #expect(coordinator.forgottenEnd == fix)

        // « Terminer » closes the run at the time of the last movement.
        await coordinator.finishAtForgottenEnd()
        #expect(coordinator.forgottenEnd == nil)
        #expect(coordinator.current == nil)
        #expect(coordinator.model().recap?.data.session.endedAt == fix)
    }

    /// An accurate point delivered now, awaited until the service processes it; returns its time.
    private func pushFix(_ fixture: RunFeatureFixture) async throws -> Date {
        let now = fixture.clock.now
        await fixture.location.push(RunTrackPoint(timestamp: now, latitude: 48.8566, longitude: 2.3522, horizontalAccuracy: 5))
        for _ in 0..<500 {
            if await fixture.service.current()?.gps == .ready { return now }
            try await Task.sleep(for: .milliseconds(2))
        }
        Issue.record("Le point n'a jamais été traité")
        return now
    }

    @Test func refreshExposesForgottenEndAfterReattach() async throws {
        // One point every 2 s, 6 m from the previous one: the last movement is at the 60th second.
        let start = RunFeatureFixture.start
        let points = stride(from: 0, through: 60, by: 2).map { second in
            RunTrackPoint(timestamp: start.addingTimeInterval(Double(second)),
                          latitude: 48.8566 + Double(second) * 3 / 111_195, longitude: 2.3522, horizontalAccuracy: 5)
        }
        let draft = RunDraft(sessionID: UUID(), launch: .free(), startedAt: start, points: points,
                             updatedAt: start.addingTimeInterval(60))
        let fixture = RunFeatureFixture(recorder: StubRunWorkoutRecorder(recoverable: true), draft: draft)
        fixture.clock.advance(minutes: 32)
        let coordinator = fixture.coordinator()
        await coordinator.refresh()
        #expect(coordinator.isPresented)
        #expect(coordinator.current?.sessionID == draft.sessionID)
        #expect(coordinator.forgottenEnd == start.addingTimeInterval(60))
    }

    @Test func dismissingForgottenEndKeepsTheRun() async throws {
        let fixture = RunFeatureFixture()
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        await coordinator.model().start()
        _ = try await pushFix(fixture)
        fixture.clock.advance(minutes: 31)
        await coordinator.refresh()
        #expect(coordinator.forgottenEnd != nil)
        coordinator.dismissForgotten()
        #expect(coordinator.forgottenEnd == nil)
        #expect(coordinator.current != nil)
    }

    @Test func refreshClosesARunFinishedElsewhere() async throws {
        let fixture = RunFeatureFixture()
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        await coordinator.model().start()
        _ = try await fixture.service.finish()
        await coordinator.refresh()
        #expect(coordinator.current == nil)
        #expect(!coordinator.isPresented)
    }

    @Test func prepareWithARunInProgressPresentsIt() async throws {
        let fixture = RunFeatureFixture()
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        await coordinator.model().start()
        coordinator.isPresented = false
        coordinator.prepare(RunLaunch(title: "Autre"))
        #expect(coordinator.isPresented)
        #expect(coordinator.model().phase == .running)
    }

    @Test func snapshotsFollowTheService() async throws {
        let fixture = RunFeatureFixture()
        let coordinator = fixture.coordinator()
        coordinator.prepare(.free())
        await coordinator.model().start()
        // A pause decided elsewhere (Live Activity) arrives through the state stream.
        await fixture.service.pause()
        try await waitUntil { coordinator.current?.isPaused == true }
        #expect(coordinator.current?.isPaused == true)
    }

    /// Waits until a condition becomes true, yielding between two reads.
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
