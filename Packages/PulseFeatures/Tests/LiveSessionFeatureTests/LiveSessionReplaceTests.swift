import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// « Remplacer » ne s'applique qu'une fois (issue #204) : un second appui pendant l'enregistrement du premier est ignoré.

@MainActor @Test func aDoubleTapOnAnAlternativeInsertsItOnce() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let bench = model.session.exercises[0]
    let pecDeck = model.session.exercises[1]
    await model.tap(set: bench.sets[0].id)
    let options = await model.replacementOptions(for: bench.id, reason: .machineBusy)
    let option = try #require(options.first)

    async let first: Void = model.replace(bench.id, with: option.exercise)
    async let second: Void = model.replace(bench.id, with: option.exercise)
    _ = await (first, second)

    #expect(model.session.exercises.map(\.id) == [bench.id, option.exercise.id, pecDeck.id])
    #expect(model.session.exercises[0].sets.count == 1)
    #expect(!model.isReplacing)
    #expect(await fixture.service.current() == model.session)
}

@MainActor @Test func aSecondReplacementWaitsForTheFirstToEnd() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let bench = model.session.exercises[0]
    let pecDeck = model.session.exercises[1]
    let benchOption = try #require(await model.replacementOptions(for: bench.id, reason: .machineBusy).first)
    let pecDeckOption = try #require(await model.replacementOptions(for: pecDeck.id, reason: .machineBusy).first)

    // Le premier remplacement est en cours d'enregistrement : le modèle refuse le second, quel qu'il soit.
    let running = Task { await model.replace(bench.id, with: benchOption.exercise) }
    await Task.yield()
    #expect(model.isReplacing)
    await model.replace(pecDeck.id, with: pecDeckOption.exercise)
    await running.value

    #expect(model.session.exercises.map(\.id) == [benchOption.exercise.id, pecDeck.id])
    #expect(!model.isReplacing)
    // Le premier terminé, un remplacement repart normalement.
    await model.replace(pecDeck.id, with: pecDeckOption.exercise)
    #expect(model.session.exercises.map(\.id) == [benchOption.exercise.id, pecDeckOption.exercise.id])
}

@MainActor @Test func aDoublePickInTheLibraryInsertsTheExerciseOnce() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let bench = model.session.exercises[0]
    await model.tap(set: bench.sets[0].id)
    let picked = ExerciseReference.content(id: "bench-press-dumbbell")

    async let first: Void = model.replace(bench.id, withPicked: picked, reason: .other)
    async let second: Void = model.replace(bench.id, withPicked: picked, reason: .other)
    _ = await (first, second)

    #expect(model.session.exercises.map(\.exercise) == [LiveFixture.bench, picked, LiveFixture.pecDeck])
    #expect(!model.isReplacing)
}

// Changer d'exercice ne repropose pas un exercice déjà fait ou remplacé dans la séance.

@MainActor @Test func theReplacedExerciseIsNotProposedAgain() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let bench = model.session.exercises[0]
    let option = try #require(await model.replacementOptions(for: bench.id, reason: .machineBusy).first)
    await model.replace(bench.id, with: option.exercise)
    let replacement = model.session.exercises[0]
    #expect(replacement.exercise == option.info.reference)

    let options = await model.replacementOptions(for: replacement.id, reason: .machineBusy)
    #expect(!options.contains { model.usedExercises.contains($0.info.reference) })
    #expect(!options.contains { $0.info.reference == bench.exercise })
    #expect(model.usedExercises.isSuperset(of: [bench.exercise, replacement.exercise]))
}
