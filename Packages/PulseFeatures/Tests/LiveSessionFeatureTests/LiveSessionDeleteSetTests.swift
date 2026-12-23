import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

// Issue #330: a validated set is no longer deleted in a single gesture, an upcoming set is.

@MainActor @Test func anUpcomingSetIsDeletedAtOnce() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let exercise = model.session.exercises[0]
    await model.requestDeleteSet(exercise.sets[1].id)
    #expect(model.session.exercises[0].sets.count == exercise.sets.count - 1)
    #expect(model.setAwaitingDeletion == nil)
}

@MainActor @Test func aValidatedSetWaitsForConfirmation() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let exercise = model.session.exercises[0]
    let set = exercise.sets[0].id
    await model.tap(set: set)
    #expect(model.session.exercises[0].sets[0].completedAt != nil)

    await model.requestDeleteSet(set)
    #expect(model.setAwaitingDeletion == set)
    #expect(model.session.exercises[0].sets.count == exercise.sets.count)

    model.cancelSetDeletion()
    #expect(model.setAwaitingDeletion == nil)
    #expect(model.session.exercises[0].sets.count == exercise.sets.count)

    await model.requestDeleteSet(set)
    await model.deleteSet(set)
    model.cancelSetDeletion()
    #expect(!model.session.exercises[0].sets.contains { $0.id == set })
    #expect(model.setAwaitingDeletion == nil)
}

@MainActor @Test func anUnknownSetAsksNothing() async throws {
    let fixture = LiveFixture()
    try await fixture.seedBenchHistory()
    let model = try await fixture.startedModel()
    let before = model.session
    await model.requestDeleteSet(UUID())
    #expect(model.setAwaitingDeletion == nil)
    #expect(model.session == before)
}
