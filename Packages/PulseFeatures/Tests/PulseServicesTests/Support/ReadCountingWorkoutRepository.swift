import Foundation
import PulseDomain
import PulseServices

/// Un dépôt de séances qui retient chaque lecture : entière (avec les séries), « en-têtes » ou limitée à des exercices, et sa
/// fenêtre.
actor ReadCountingWorkoutRepository: WorkoutRepository {
    struct Read: Equatable {
        var from: Date
        var to: Date
    }

    private let inner: InMemoryWorkoutRepository
    private(set) var fullReads: [Read] = []
    private(set) var headerReads: [Read] = []
    /// Les lectures limitées aux séances de certains exercices (#214).
    private(set) var exerciseReads: [Set<ExerciseReference>] = []

    init(inner: InMemoryWorkoutRepository = InMemoryWorkoutRepository()) {
        self.inner = inner
    }

    func reset() {
        fullReads = []
        headerReads = []
        exerciseReads = []
    }

    /// Vrai si une lecture entière a remonté tout l'historique, avec ses séries.
    var readTheWholeHistory: Bool { fullReads.contains { $0.from == .distantPast } }

    func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession] {
        exerciseReads.append(exercises)
        return try await inner.sessions(containing: exercises, from: from, to: to)
    }

    func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date? {
        try await inner.oldestRecordedStart(before: date, excluding: excluded)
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
