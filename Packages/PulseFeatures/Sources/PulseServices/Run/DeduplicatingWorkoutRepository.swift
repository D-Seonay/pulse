import Foundation
import PulseDomain

/// The repository that Today, Planning, Stats and History see: it hides the watch runs already covered by
/// a Pulse run (`RunDuplicates`). `WorkoutHistory` keeps the raw repository, it must see the imported sessions to align them.
public struct DeduplicatingWorkoutRepository: WorkoutRepository {
    private static let margin: TimeInterval = 24 * 3_600

    private let base: any WorkoutRepository

    public init(base: any WorkoutRepository) {
        self.base = base
    }

    /// Reads one more day on each side so that the duplicate of a run near an edge is seen, resolves, then trims back.
    public func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        let wide = try await base.sessions(from: from.addingTimeInterval(-Self.margin), to: to.addingTimeInterval(Self.margin))
        return RunDuplicates.resolve(wide).filter { $0.startedAt >= from && $0.startedAt < to }
    }

    /// The same sessions without their sets, through the repository's « en-têtes » read: duplicates are resolved on the header.
    public func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] {
        let wide = try await base.sessionHeaders(from: from.addingTimeInterval(-Self.margin), to: to.addingTimeInterval(Self.margin))
        return RunDuplicates.resolve(wide).filter { $0.startedAt >= from && $0.startedAt < to }
    }

    /// The hidden duplicates are watch sessions: the count of Pulse sessions is the raw repository's.
    public func completedPulseSessionCount(kind: SessionKind) async throws -> Int {
        try await base.completedPulseSessionCount(kind: kind)
    }

    /// The hidden duplicates come from Apple Health: they never set the start of the history, read from the raw repository.
    public func oldestRecordedStart() async throws -> Date? {
        try await base.oldestRecordedStart()
    }

    public func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date? {
        try await base.oldestRecordedStart(before: date, excluding: excluded)
    }

    /// Sessions that have sets are strength training: none is a run duplicate or borrows its heart rate, so
    /// reading the raw repository already gives what `sessions(from:to:)` would return filtered.
    public func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession] {
        try await base.sessions(containing: exercises, from: from, to: to)
    }

    /// A Pulse run is read with the heart rate and estimated RPE of its duplicate, as in the lists.
    public func session(id: UUID) async throws -> WorkoutSession? {
        guard let session = try await base.session(id: id), RunDuplicates.isPulseRun(session) else {
            return try await base.session(id: id)
        }
        let window = try await base.sessions(from: session.startedAt.addingTimeInterval(-Self.margin),
                                             to: RunDuplicates.end(of: session).addingTimeInterval(Self.margin))
        return RunDuplicates.resolve(window).first { $0.id == id } ?? session
    }

    /// A Pulse run already saved keeps its heart rate and estimated RPE in the store: what the read borrowed from a watch
    /// duplicate never goes in (values read from Apple Health stay local, spec M8). A new run keeps the live heart rate.
    public func save(_ session: WorkoutSession) async throws {
        guard RunDuplicates.isPulseRun(session), let stored = try await base.session(id: session.id) else {
            return try await base.save(session)
        }
        var kept = session
        kept.averageHeartRate = stored.averageHeartRate
        kept.estimatedRPE = stored.estimatedRPE
        try await base.save(kept)
    }

    public func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }

    public func missingSets(among ids: Set<UUID>) async throws -> Set<UUID> {
        try await base.missingSets(among: ids)
    }

    public func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        try await base.lastSets(for: exercise, startedBefore: date)
    }

    public func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession] {
        try await base.recentSessions(for: exercise, startedBefore: date, limit: limit)
    }
}
