import PulseDomain
@testable import PulsePersistence
import PulseRepositoryContracts
import Testing

/// Les vrais dépôts suivent le contrat que leurs doublures en mémoire suivent aussi (#216, `RepositoryContract`).
@Test func theSwiftDataRepositoriesFollowTheSharedContract() async throws {
    #expect(try await RepositoryContract.userExercises(SwiftDataUserExerciseRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.workouts(SwiftDataWorkoutRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.supplements(SwiftDataSupplementRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.personalRecords(
        SwiftDataPersonalRecordRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.painEpisodes(SwiftDataPainEpisodeRepository(modelContainer: try TestContainer.make())) == [])
}
