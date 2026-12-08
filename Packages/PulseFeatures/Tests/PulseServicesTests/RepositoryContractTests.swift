import PulseDomain
import PulseRepositoryContracts
import PulseServices
import Testing

/// Les doublures en mémoire suivent le contrat que les vrais dépôts SwiftData suivent aussi (#216, `RepositoryContract`).
struct RepositoryContractTests {
    @Test func theInMemoryDoublesFollowTheSharedContract() async throws {
        #expect(try await RepositoryContract.userExercises(InMemoryUserExerciseRepository()) == [])
        #expect(try await RepositoryContract.workouts(InMemoryWorkoutRepository()) == [])
        #expect(try await RepositoryContract.supplements(InMemorySupplementRepository()) == [])
        #expect(try await RepositoryContract.personalRecords(InMemoryPersonalRecordRepository()) == [])
        #expect(try await RepositoryContract.painEpisodes(InMemoryPainEpisodeRepository()) == [])
    }
}
