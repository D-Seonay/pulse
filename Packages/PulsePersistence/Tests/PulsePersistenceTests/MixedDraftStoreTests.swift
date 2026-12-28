import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

private func draft(sessionID: UUID = UUID(), stepEnds: [Double] = []) -> MixedDraft {
    let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
        MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 6)
    ])
    let pause = RunPause(start: Fixed.t0.addingTimeInterval(60), end: Fixed.t0.addingTimeInterval(90))
    return MixedDraft(sessionID: sessionID, programID: UUID(), routineDayID: UUID(), title: "Hyrox", circuit: circuit,
                      startedAt: Fixed.t0, pauses: [pause],
                      stepEnds: stepEnds, updatedAt: Fixed.t0.addingTimeInterval(Double(stepEnds.count) * 300))
}

/// A single slot: a later save of the same session rewrites it, a save of another session replaces it, `clear` empties it.
@Test func draftStoreSavesLoadsAndClears() async throws {
    let container = try TestContainer.make()
    let store = SwiftDataMixedDraftStore(modelContainer: container)
    #expect(try await store.load() == nil)
    let id = UUID()
    try await store.save(draft(sessionID: id, stepEnds: [280]))
    let later = draft(sessionID: id, stepEnds: [280, 610])
    try await store.save(later)
    #expect(try await SwiftDataMixedDraftStore(modelContainer: container).load() == later)
    let other = draft()
    try await store.save(other)
    #expect(try await store.load() == other)
    #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredMixedDraft>()) == 1)
    try await store.clear()
    #expect(try await store.load() == nil)
    #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredMixedDraft>()) == 0)
}

/// A draft that can no longer be read (written by a newer version) loads as no draft rather than failing the resume.
@Test func unreadableDraftLoadsAsNothing() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let row = StoredMixedDraft(id: UUID())
    row.payload = Data("not JSON".utf8)
    context.insert(row)
    try context.save()
    #expect(try await SwiftDataMixedDraftStore(modelContainer: container).load() == nil)
}
