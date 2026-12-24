import PulseDomain
@testable import PulsePersistence
import PulseRepositoryContracts
import Testing

/// The real repositories follow the contract that their in-memory fakes also follow (#216, `RepositoryContract`).
@Test func theSwiftDataRepositoriesFollowTheSharedContract() async throws {
    #expect(try await RepositoryContract.userExercises(SwiftDataUserExerciseRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.workouts(SwiftDataWorkoutRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.supplements(SwiftDataSupplementRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.personalRecords(
        SwiftDataPersonalRecordRepository(modelContainer: try TestContainer.make())) == [])
    #expect(try await RepositoryContract.painEpisodes(SwiftDataPainEpisodeRepository(modelContainer: try TestContainer.make())) == [])
}
