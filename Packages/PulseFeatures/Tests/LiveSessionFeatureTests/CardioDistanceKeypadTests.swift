import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// The distance of a cardio set: typed in kilometres (or miles), stored in metres, reached with « Suivant » after the duration.
private let treadmill = ExerciseReference.content(id: "treadmill")
private let cardioLaunch = SessionLaunch(
    title: "Cardio",
    day: RoutineDay(order: 0, name: "Cardio", kind: .strength, exercises: [
        RoutineExercise(order: 0, exercise: treadmill, sets: 2, repsMin: 600, repsMax: 1_200, targetRPE: 7, restSeconds: 60)
    ]),
    policy: ProgressionPolicy(allowsIncrease: true))

@Test func aDistanceIsTypedInKilometresAndStoredInMetres() {
    var input = KeypadInput(field: .distance, increment: 2.5, units: PulseUnits(measurementSystem: .metric))
    input.apply(.digit(3))
    input.apply(.comma)
    input.apply(.digit(2))
    #expect(input.text == "3,2" && input.value == 3_200)
    input.apply(.plus)
    #expect(input.text == "3,3" && input.value == 3_300)
    input.start(with: 5_000)
    #expect(input.text == "5")
}

@Test func aDistanceIsTypedInMilesInAMilesRegion() throws {
    var input = KeypadInput(field: .distance, increment: 2.5, units: PulseUnits(measurementSystem: .us))
    input.apply(.digit(2))
    #expect(abs(try #require(input.value) - 3_218.688) < 0.001)
}

@MainActor @Test func nextGoesFromTheDurationToTheDistanceThenToTheNextSet() async throws {
    let fixture = LiveFixture()
    let model = try await fixture.startedModel(cardioLaunch)
    let exercise = model.session.exercises[0]
    model.focus(KeypadField(exercise: exercise.id, set: exercise.sets[0].id, kind: .duration))
    await model.keypadKey(.next)
    #expect(model.focus == KeypadField(exercise: exercise.id, set: exercise.sets[0].id, kind: .distance))
    await model.keypadKey(.digit(4))
    #expect(model.session.exercises[0].sets[0].distanceMeters != nil)
    #expect(!model.session.exercises[0].sets[0].isEdited)
    await model.keypadKey(.next)
    #expect(model.focus == KeypadField(exercise: exercise.id, set: exercise.sets[1].id, kind: .duration))
}

@Test func theDistanceCellHasItsTitleAndIsNeverShownAsProposed() {
    let set = LiveSet(proposed: ProposedSet(durationSeconds: 600), previous: nil)
    #expect(!LiveSetRow.isProposed(.distance, in: set))
    #expect(LiveSetRow.cellTitle(for: .distance, loadKind: .bodyweight, units: PulseUnits(measurementSystem: .metric))
        == "Distance (km)")
}
