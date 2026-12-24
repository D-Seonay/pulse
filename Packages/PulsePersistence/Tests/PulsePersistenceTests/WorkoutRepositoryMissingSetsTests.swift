import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Sets that have not yet arrived from iCloud (#275): no row, or a row without its session. A deleted set keeps its row: its
/// records can go.
struct WorkoutRepositoryMissingSetsTests {
    @Test func onlySetsWithoutARowOrASessionAreMissing() async throws {
        let container = try TestContainer.make()
        let repository = SwiftDataWorkoutRepository(modelContainer: container)
        let kept = Sample.session()
        let deleted = Sample.session(startedAt: Fixed.t1)
        try await repository.save(kept)
        try await repository.save(deleted)
        try await repository.delete(id: deleted.id)
        // A set that arrived before its session.
        let context = ModelContext(container)
        let orphan = StoredWorkoutSet(Sample.set(order: 1), updatedAt: Fixed.t2)
        context.insert(orphan)
        try context.save()
        let unknown = UUID()

        let asked = Set([kept.sets[0].id, deleted.sets[0].id, orphan.id, unknown])
        // Read the way the records recalculation reads it, through the contract.
        let workouts: any WorkoutRepository = repository
        #expect(try await workouts.missingSets(among: asked) == [orphan.id, unknown])
        #expect(try await workouts.missingSets(among: []).isEmpty)
    }

    /// A Pulse session turned into an Apple Health session leaves the synced store with its sets, without a trace: its records go
    /// with it, instead of waiting for sets that will never come back (#275).
    @Test func aSessionMovedToAppleHealthTakesItsRecordsAlong() async throws {
        let container = try TestContainer.make()
        let workouts = SwiftDataWorkoutRepository(modelContainer: container)
        let records = SwiftDataPersonalRecordRepository(modelContainer: container)
        var session = Sample.session()
        try await workouts.save(session)
        let set = session.sets[1]
        var record = Sample.record()
        record.sessionID = session.id
        record.setID = set.id
        try await records.save(record)
        let other = Sample.record()
        try await records.save(other)

        session.source = .appleHealth
        session.sets = []
        try await workouts.save(session)
        #expect(try await records.records(for: nil).map(\.id) == [other.id])
        let contract: any WorkoutRepository = workouts
        #expect(try await contract.missingSets(among: [set.id]) == [set.id])
    }
}
