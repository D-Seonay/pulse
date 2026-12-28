import Foundation
import PulseDomain
import PulseServices
import Testing

@testable import MixedSessionFeature

/// Every way a session ends leads to its recap, even while the service is still saving it.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixedSessionEndTests {
    /// A started session in the « Annuler » window of its last step: six steps done, 30 s each, and the clock 2 s after the
    /// last tap, so a new « Terminer » saves it at once.
    private func modelOnTheLastStep(_ fixture: MixedFeatureFixture, _ coordinator: MixedCoordinator) async throws -> MixedModel {
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        for _ in 0..<6 { await fixture.advance(model, after: 30) }
        fixture.clock.advance(seconds: 2)
        #expect(model.isFinishing)
        #expect(model.recap == nil)
        return model
    }

    /// Lets the other tasks of the main actor run, up to a bound, until `condition` holds.
    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<500 where !condition() {
            try? await Task.sleep(for: .milliseconds(2))
        }
    }

    /// « Terminer » on the Live Activity: only the state stream hears the end, and the recap opens.
    @Test func endFromTheLiveActivityOpensTheRecap() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await modelOnTheLastStep(fixture, coordinator)
        await fixture.service.handle(.advance)
        await waitUntil { model.recap != nil }
        #expect(model.recap?.rows.count == 6)
        #expect(model.recap?.isStopped == false)
        #expect(coordinator.isPresented)
    }

    /// A second tap while the last step is being saved does nothing, and the recap opens once it is saved.
    @Test func secondAdvanceDuringTheFinishKeepsTheRecap() async throws {
        let gate = Gate()
        let fixture = MixedFeatureFixture(finishGate: gate)
        let coordinator = fixture.coordinator()
        let model = try await modelOnTheLastStep(fixture, coordinator)
        let finishing = Task { await model.advance() }
        await gate.waitForArrival()
        #expect(model.isBusy)
        await model.advance()
        #expect(model.recap == nil)

        await gate.open()
        await finishing.value
        #expect(model.recap?.rows.count == 6)
        #expect(!model.isBusy)
    }

    /// « Arrêter → Enregistrer » while a finish from the Live Activity is being saved: the recap of the whole session opens.
    @Test func stopDuringTheFinishKeepsTheRecap() async throws {
        let gate = Gate()
        let fixture = MixedFeatureFixture(finishGate: gate)
        let coordinator = fixture.coordinator()
        let model = try await modelOnTheLastStep(fixture, coordinator)
        let finishing = Task { await fixture.service.handle(.advance) }
        await gate.waitForArrival()
        let stopping = Task { await model.stop(saving: true) }
        for _ in 0..<20 { await Task.yield() }

        await gate.open()
        await stopping.value
        await finishing.value
        #expect(model.recap?.rows.count == 6)
        #expect(model.recap?.isStopped == false)
    }

    /// Back in the foreground while a finish from the Live Activity is being saved: the recap opens instead of the flow closing.
    @Test func refreshDuringTheFinishKeepsTheRecap() async throws {
        let gate = Gate()
        let fixture = MixedFeatureFixture(finishGate: gate)
        let coordinator = fixture.coordinator()
        let model = try await modelOnTheLastStep(fixture, coordinator)
        let finishing = Task { await fixture.service.handle(.advance) }
        await gate.waitForArrival()
        let refreshing = Task { await coordinator.refresh() }
        for _ in 0..<20 { await Task.yield() }

        await gate.open()
        await refreshing.value
        await finishing.value
        await waitUntil { model.recap != nil }
        #expect(model.recap?.rows.count == 6)
        #expect(coordinator.model === model)
    }

    /// The process died after a finish from the Live Activity: the next launch opens the recap still owed, until « Terminer ».
    @Test func aRecapOwedReopensAfterARelaunch() async throws {
        let fixture = MixedFeatureFixture()
        try await fixture.service.start(MixedFeatureFixture.launch, circuit: MixedFeatureFixture.circuit)
        for _ in 0..<6 {
            fixture.clock.advance(seconds: 30)
            await fixture.service.handle(.advance)
        }
        fixture.clock.advance(seconds: 2)
        await fixture.service.handle(.advance)
        #expect(await fixture.service.current() == nil)

        let relaunched = fixture.relaunchedCoordinator()
        await relaunched.refresh()
        let recap = try #require(relaunched.model?.recap)
        #expect(relaunched.isPresented)
        #expect(recap.rows.map(\.name) == ["Course", "SkiErg", "Wall ball", "Course", "SkiErg", "Wall ball"])
        #expect(recap.isStopped == nil)
        #expect(recap.totalTitle == "Temps des étapes faites")
        #expect(recap.headerTitle == "Séance enregistrée")
        #expect(recap.totalText == "3:00")

        await recap.finish()
        #expect(relaunched.model == nil)
        let again = fixture.relaunchedCoordinator()
        await again.refresh()
        #expect(again.model == nil)
        #expect(!again.isPresented)
    }
}
