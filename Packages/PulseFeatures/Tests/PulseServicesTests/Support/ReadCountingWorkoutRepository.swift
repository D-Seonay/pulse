import Foundation
import PulseDomain
import PulseServices

/// Un dépôt de séances qui retient chaque lecture : entière (avec les séries) ou « en-têtes », et sa fenêtre.
actor ReadCountingWorkoutRepository: WorkoutRepository {
    struct Read: Equatable {
        var from: Date
        var to: Date
    }

    private let inner: InMemoryWorkoutRepository
    private(set) var fullReads: [Read] = []
    private(set) var headerReads: [Read] = []

    init(inner: InMemoryWorkoutRepository = InMemoryWorkoutRepository()) {
        self.inner = inner
    }

    func reset() {
        fullReads = []
        headerReads = []
    }

    func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        fullReads.append(Read(from: from, to: to))
        return try await inner.sessions(from: from, to: to)
    }

    func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] {
        headerReads.append(Read(from: from, to: to))
        return try await inner.sessionHeaders(from: from, to: to)
    }

    func session(id: UUID) async throws -> WorkoutSession? { try await inner.session(id: id) }
    func save(_ session: WorkoutSession) async throws { try await inner.save(session) }
    func delete(id: UUID) async throws { try await inner.delete(id: id) }
    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        try await inner.lastSets(for: exercise, startedBefore: date)
    }
}
