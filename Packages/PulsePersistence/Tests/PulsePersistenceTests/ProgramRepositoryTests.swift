import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

@Test func programSaveReadsBackSortedAndDeleteHides() async throws {
    let repo = SwiftDataProgramRepository(modelContainer: try TestContainer.make())
    let program = Sample.program()
    let before = Date()
    try await repo.save(program)
    let loaded = try #require(try await repo.program(id: program.id))
    #expect(loaded.days == program.days && loaded.weekLayout == program.weekLayout && loaded.templateID == "ppl-3")
    #expect(loaded.updatedAt >= before && loaded.createdAt == program.createdAt)
    try await repo.delete(id: program.id)
    #expect(try await repo.program(id: program.id) == nil)
    #expect(try await repo.programs(includeArchived: true).isEmpty)
}

@Test func programSaveRemovingADayDeletesItLogically() async throws {
    let repo = SwiftDataProgramRepository(modelContainer: try TestContainer.make())
    var program = Sample.program(days: 2)
    try await repo.save(program)
    program.days.removeLast()
    try await repo.save(program)
    #expect(try await repo.program(id: program.id)?.days.count == 1)
    let context = ModelContext(repo.modelContainer)
    let days = try context.fetch(FetchDescriptor<StoredRoutineDay>())
    #expect(days.count == 2 && days.filter { $0.deletedAt != nil }.count == 1)
}

@Test func programsOrderedByCreatedAtThenNameAndArchivedFilter() async throws {
    let repo = SwiftDataProgramRepository(modelContainer: try TestContainer.make())
    var second = Sample.program()
    second.name = "B"
    second.createdAt = Fixed.t2
    var first = Sample.program()
    first.name = "A"
    first.createdAt = Fixed.t1
    var archived = Sample.program()
    archived.name = "Z"
    archived.createdAt = Fixed.t0
    archived.isArchived = true
    for program in [second, first, archived] { try await repo.save(program) }
    #expect(try await repo.programs(includeArchived: false).map(\.name) == ["A", "B"])
    #expect(try await repo.programs(includeArchived: true).map(\.name) == ["Z", "A", "B"])
}

/// A Hyrox-style circuit: 2 rounds of a 1 km run then 100 wall balls at 6 kg.
private let circuit = MixedCircuit(rounds: 2, steps: [
    MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
    MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 6)
])

@Test func mixedCircuitRoundTrips() async throws {
    let repo = SwiftDataProgramRepository(modelContainer: try TestContainer.make())
    var program = Sample.program()
    program.days[0].mixedCircuit = circuit
    try await repo.save(program)
    let loaded = try #require(try await repo.program(id: program.id))
    #expect(loaded.days[0].mixedCircuit == circuit && loaded.days[1].mixedCircuit == nil)
    program.days[0].mixedCircuit = nil
    try await repo.save(program)
    #expect(try await repo.program(id: program.id)?.days[0].mixedCircuit == nil)
}

/// A circuit this version cannot read (a target from a newer version) is never erased when the day is saved again without
/// one; a circuit chosen here replaces it.
@Test func unreadableCircuitColumnIsKept() throws {
    let day = RoutineDay(order: 0, name: "Hyrox", kind: .strength)
    let stored = StoredRoutineDay(day, updatedAt: Fixed.t0)
    let future = Data(#"{"rounds":2,"steps":[{"exercise":"running","target":{"calories":20}}]}"#.utf8)
    stored.mixedCircuit = future
    #expect(stored.toDomain().mixedCircuit == nil)
    stored.apply(stored.toDomain(), updatedAt: Fixed.t1)
    #expect(stored.mixedCircuit == future)
    var chosen = day
    chosen.mixedCircuit = circuit
    stored.apply(chosen, updatedAt: Fixed.t2)
    #expect(stored.toDomain().mixedCircuit == circuit)
}
