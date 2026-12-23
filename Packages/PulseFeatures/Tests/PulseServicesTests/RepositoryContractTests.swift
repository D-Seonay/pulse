import PulseDomain
import PulseRepositoryContracts
import PulseServices
import Testing

/// The in-memory fakes follow the contract that the real SwiftData repositories also follow (#216, `RepositoryContract`).
struct RepositoryContractTests {
    @Test func theInMemoryDoublesFollowTheSharedContract() async throws {
        #expect(try await RepositoryContract.userExercises(InMemoryUserExerciseRepository()) == [])
        #expect(try await RepositoryContract.workouts(InMemoryWorkoutRepository()) == [])
        #expect(try await RepositoryContract.supplements(InMemorySupplementRepository()) == [])
        #expect(try await RepositoryContract.personalRecords(InMemoryPersonalRecordRepository()) == [])
        #expect(try await RepositoryContract.painEpisodes(InMemoryPainEpisodeRepository()) == [])
    }
}
