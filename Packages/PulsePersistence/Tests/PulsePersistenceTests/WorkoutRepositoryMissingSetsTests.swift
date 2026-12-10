import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Les séries pas encore arrivées d'iCloud (#275) : aucune ligne, ou une ligne sans sa séance. Une série supprimée garde sa
/// ligne : ses records peuvent partir.
struct WorkoutRepositoryMissingSetsTests {
    @Test func onlySetsWithoutARowOrASessionAreMissing() async throws {
        let container = try TestContainer.make()
        let repository = SwiftDataWorkoutRepository(modelContainer: container)
        let kept = Sample.session()
        let deleted = Sample.session(startedAt: Fixed.t1)
        try await repository.save(kept)
        try await repository.save(deleted)
        try await repository.delete(id: deleted.id)
        // Une série arrivée avant sa séance.
        let context = ModelContext(container)
        let orphan = StoredWorkoutSet(Sample.set(order: 1), updatedAt: Fixed.t2)
        context.insert(orphan)
        try context.save()
        let unknown = UUID()

        let asked = Set([kept.sets[0].id, deleted.sets[0].id, orphan.id, unknown])
        // Lu comme le recalcul des records le lit, à travers le contrat.
        let workouts: any WorkoutRepository = repository
        #expect(try await workouts.missingSets(among: asked) == [orphan.id, unknown])
        #expect(try await workouts.missingSets(among: []).isEmpty)
    }
}
