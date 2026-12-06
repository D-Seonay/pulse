import Foundation
import PulseDomain
import PulseServices

/// Un dépôt de séances qui délègue à `inner`, et dont on peut faire échouer les lectures d'une séance ou les écritures.
actor SwitchableWorkoutRepository: WorkoutRepository {
    struct Failure: Error {}

    private let inner: any WorkoutRepository
    private var failsOnRead = false
    private var failsOnSave = false

    init(inner: any WorkoutRepository) {
        self.inner = inner
    }

    func setFailsOnRead(_ fails: Bool) {
        failsOnRead = fails
    }

    func setFailsOnSave(_ fails: Bool) {
        failsOnSave = fails
    }

    func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        try await inner.sessions(from: from, to: to)
    }

    func session(id: UUID) async throws -> WorkoutSession? {
        if failsOnRead { throw Failure() }
        return try await inner.session(id: id)
    }

    func save(_ session: WorkoutSession) async throws {
        if failsOnSave { throw Failure() }
        try await inner.save(session)
    }

    func delete(id: UUID) async throws {
        try await inner.delete(id: id)
    }

    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        try await inner.lastSets(for: exercise, startedBefore: date)
    }
}
