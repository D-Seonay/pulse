import Foundation

public protocol WorkoutRepository: Sendable {
    /// Sessions whose `startedAt` is in `[from, to)`, sorted by ascending date.
    func sessions(from: Date, to: Date) async throws -> [WorkoutSession]
    /// The same sessions, in the same order, without their sets (`sets` empty): for callers that only read the header (date, kind,
    /// status, duration, RPE, distance). The SwiftData store then loads no sets.
    func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession]
    /// The sessions of `[from, to)` that have at least one set of one of the `exercises`, whole (with all their sets, those
    /// of other exercises included) and in the order of `sessions(from:to:)`: exactly what this read would return once
    /// filtered. Records, plateaus and an exercise's recap only read its sessions (#214).
    func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession]
    func session(id: UUID) async throws -> WorkoutSession?
    /// Saves the session and its sets.
    func save(_ session: WorkoutSession) async throws
    func delete(id: UUID) async throws
    /// Non-warm-up sets (working, drop, failure) of the last finished or abandoned, non-deleted session
    /// containing the exercise and started before `date`, sorted by order. A session in progress is not « la dernière fois ».
    /// A session entered after the fact (spec M4 §19.4) thus reads the history prior to its start. A session done as an applied
    /// deload (`WorkoutSession.isDeloaded`) is never « la dernière fois »: suggested loads start again from the session
    /// before the deload.
    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet]
    /// The last `limit` finished or abandoned, non-deleted sessions containing the exercise outside warm-up and
    /// started before `date`, from the most recent to the oldest, deloads included (marked): the break since the
    /// last time, repeated failures and the note to pick up.
    func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession]
    /// The number of Pulse sessions (`source == .pulse`) of this kind, finished and non-deleted: the rating prompt.
    func completedPulseSessionCount(kind: SessionKind) async throws -> Int
    /// The start of the oldest non-deleted session that does not come from Apple Health, or `nil` with none: the start of
    /// the training history, which the Today tab reads on each run.
    func oldestRecordedStart() async throws -> Date?
    /// The same start, read on only the sessions started before `date` and without the `excluded` session: the recap of a
    /// past session only sees what precedes it, and a session already written does not count for itself.
    func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date?
    /// Among these sets, those that have not yet arrived from iCloud: the store has no trace of them, neither active nor
    /// deleted, or has them without their session. On a new device, the first import brings the history in pieces: the
    /// records recomputation does not remove a record whose set is still missing (#275).
    func missingSets(among ids: Set<UUID>) async throws -> Set<UUID>
}

extension WorkoutRepository {
    /// By default, reads whole sessions then removes their sets; the SwiftData store does not load them.
    public func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] {
        try await sessions(from: from, to: to).map(\.header)
    }

    /// By default, reads all sessions; the SwiftData store only reads the oldest.
    public func oldestRecordedStart() async throws -> Date? {
        try await sessions(from: .distantPast, to: .distantFuture).lazy.filter { $0.source != .appleHealth }.map(\.startedAt).min()
    }

    /// By default, reads the headers from before `date`; the SwiftData store only reads the two oldest.
    public func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date? {
        try await sessionHeaders(from: .distantPast, to: date).lazy
            .filter { $0.source != .appleHealth && $0.id != excluded }.map(\.startedAt).min()
    }

    /// By default, reads whole sessions then filters them; the SwiftData store starts from the sets of these exercises.
    public func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession] {
        try await sessions(from: from, to: to).filter { session in session.sets.contains { exercises.contains($0.exercise) } }
    }

    /// By default, none: a repository without sync never has a partial history.
    public func missingSets(among ids: Set<UUID>) async throws -> Set<UUID> {
        []
    }

    /// By default, counts the sessions read; the SwiftData store counts without loading them.
    public func completedPulseSessionCount(kind: SessionKind) async throws -> Int {
        try await sessions(from: .distantPast, to: .distantFuture)
            .filter { $0.status == .completed && $0.source == .pulse && $0.kind == kind }.count
    }

    /// By default, reads all sessions from before `date`; the SwiftData store only reads the sets of the exercise.
    public func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession] {
        let finished = try await sessions(from: .distantPast, to: date).filter { $0.status != .inProgress }
        let ordered = finished.sorted { ($0.startedAt, $0.createdAt) > ($1.startedAt, $1.createdAt) }
        return Array(ordered.lazy.compactMap { RecentExerciseSession($0, exercise: exercise) }.prefix(max(0, limit)))
    }

    /// The sets of the last time, whatever its date.
    public func lastSets(for exercise: ExerciseReference) async throws -> [WorkoutSet] {
        try await lastSets(for: exercise, startedBefore: .distantFuture)
    }
}
