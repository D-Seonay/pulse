import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing

@testable import MixedSessionFeature

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixedModelTests {
    // MARK: Start

    /// The wall balls start at the load of the last session of the day, not the template's; unweighted steps have no cell.
    @Test func startPhaseShowsPrefilledLoads() async throws {
        let fixture = MixedFeatureFixture()
        try await fixture.seedPreviousSession(wallBallKg: 9)
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)

        #expect(model.phase == .start(MixedFeatureFixture.launch))
        #expect(model.loadKg(forStepAt: 2) == 9)
        #expect(model.loadText(forStepAt: 2) == "9 kg")
        #expect(model.loadText(forStepAt: 0) == nil)
        #expect(model.loadText(forStepAt: 1) == nil)
        #expect(model.startRounds.map(\.round) == [1, 2])
        #expect(model.startRounds.first?.rows.map(\.name) == ["Course", "SkiErg", "Wall ball"])
        #expect(model.runDistanceText == "2 km de course")
    }

    /// With no previous session, the template's load stays.
    @Test func startPhaseKeepsTheTemplateLoadWithoutHistory() async throws {
        let fixture = MixedFeatureFixture()
        let model = try await fixture.preparedModel(fixture.coordinator())
        #expect(model.loadKg(forStepAt: 2) == 6)
    }

    /// The keypad edits the load of a step, and « Démarrer » starts the circuit with it.
    @Test func keypadEditsTheLoadUsedAtStart() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        model.editLoad(forStepAt: 2)
        #expect(model.editedStepIndex == 2)
        model.press(.digit(8))
        model.press(.plus)
        #expect(model.loadKg(forStepAt: 2) == 9.25)
        model.closeKeypad()
        #expect(model.editedStepIndex == nil)

        await model.start()
        #expect(model.phase == .running)
        #expect(coordinator.current?.draft.circuit.steps[2].loadKg == 9.25)
    }

    // MARK: Running

    @Test func advanceButtonReadsTerminerOnTheLastStep() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        #expect(model.advanceTitle == "Étape suivante")
        #expect(model.progressText == "Tour 1/2")
        for _ in 0..<5 { await fixture.advance(model, after: 30) }
        #expect(model.isLastStep)
        #expect(model.advanceTitle == "Terminer")
        #expect(model.progressText == "Tour 2/2")

        // The last tap stops the clock; « Annuler » stays and « Terminer » saves the session at once.
        await fixture.advance(model, after: 30)
        #expect(model.isFinishing && model.showsUndo && model.recap == nil)
        #expect(model.advanceTitle == "Terminer")
        #expect(model.currentPosition == nil && model.progressText == nil)
        await fixture.advance(model, after: 1)
        #expect(model.recap == nil)
        await fixture.advance(model, after: 1)
        let recap = try #require(model.recap)
        #expect(coordinator.current == nil)
        #expect(recap.rows.count == 6)
        #expect(recap.totalTitle == "Temps total")
        #expect(recap.totalText == "3:00")
    }

    @Test func undoChipFollowsCanUndo() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        #expect(!model.showsUndo)

        await fixture.advance(model, after: 30)
        #expect(model.showsUndo)
        #expect(model.currentPosition?.index == 1)

        await model.undo()
        #expect(!model.showsUndo)
        #expect(model.currentPosition?.index == 0)

        // The chip goes away once the undo window is over.
        await fixture.advance(model, after: 10)
        #expect(model.showsUndo)
        fixture.clock.advance(seconds: MixedSessionService.undoWindow + 1)
        await coordinator.refresh()
        #expect(!model.showsUndo)
    }

    /// « Arrêter → Enregistrer » keeps the completed steps, and the recap says its total only counts them.
    @Test func stopSavingOpensTheRecapOfTheCompletedSteps() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        await fixture.advance(model, after: 40)
        fixture.clock.advance(seconds: 20)
        await model.stop(saving: true)

        let recap = try #require(model.recap)
        #expect(recap.rows.count == 1)
        #expect(recap.isStopped == true)
        #expect(recap.totalTitle == "Temps des étapes faites")
        #expect(recap.totalText == "0:40")
        #expect(coordinator.isPresented)
    }

    /// « Arrêter → Supprimer » saves nothing and closes the flow.
    @Test func stopDiscardingClosesTheFlow() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        await fixture.advance(model, after: 40)
        await model.stop(saving: false)

        #expect(coordinator.model == nil)
        #expect(!coordinator.isPresented)
        #expect(coordinator.current == nil)
        #expect(try await fixture.workouts.sessionHeaders(from: .distantPast, to: .distantFuture).isEmpty)
    }

    /// Against the previous session of the day, each step shows its signed difference.
    @Test func recapComparesWithThePreviousSession() async throws {
        let fixture = MixedFeatureFixture()
        try await fixture.seedPreviousSession(wallBallKg: 6)
        // Kept alive by the test, as by the app: the model does not retain its coordinator.
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        await fixture.advance(model, after: 300)
        await model.stop(saving: true)
        let recap = try #require(model.recap)
        #expect(recap.rows.first?.deltaText == "+0:10")
        #expect(recap.rows.first?.name == "Course")
    }

    // MARK: Texts

    @Test func deltaTextIsSignedAndRounded() {
        #expect(MixedScreenText.delta(-12.4) == "\u{2212}0:12")
        #expect(MixedScreenText.delta(8) == "+0:08")
        #expect(MixedScreenText.delta(-12.5) == "\u{2212}0:13")
        #expect(MixedScreenText.delta(72) == "+1:12")
        #expect(MixedScreenText.delta(nil) == nil)
        #expect(MixedScreenText.deltaSpoken(-12.4) == "12 secondes plus rapide")
        #expect(MixedScreenText.deltaSpoken(8) == "8 secondes plus lent")
    }

    @Test func textsReadInEnglish() {
        let english = AppLanguage.inEnglish {
            [MixedScreenText.advanceTitle(isLast: false), MixedScreenText.advanceTitle(isLast: true),
             MixedScreenText.roundProgress(round: 2, of: 4)]
        }
        #expect(english == ["Next step", "Finish", "Round 2/4"])
    }

    /// « Annuler » after the last step puts it back as current; leaving the screen in that window saves the session.
    @Test func theLastStepCanBeUndoneOrSavedByLeaving() async throws {
        let fixture = MixedFeatureFixture()
        let coordinator = fixture.coordinator()
        let model = try await fixture.preparedModel(coordinator)
        await model.start()
        for _ in 0..<6 { await fixture.advance(model, after: 30) }
        fixture.clock.advance(seconds: 1)
        await model.undo()
        #expect(!model.isFinishing && model.isLastStep)
        #expect(model.snapshot?.progress.currentStepSeconds == 31)

        await fixture.advance(model, after: 4)
        #expect(model.isFinishing)
        await model.minimize()
        let recap = try #require(model.recap)
        #expect(recap.rows.count == 6)
        #expect(coordinator.isPresented)
    }
}
