import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Recomputes personal records from the whole history (spec M4 §8.2): after an import, a deletion or a corrected
/// session; a session that is added recomputes only its exercises. Its recomputes go one after the other through the same
/// queue, so that none writes the records of a history another is rereading.
///
/// Partial history (#275): on a new device, the first iCloud import brings the history in pieces. As long as a set that a
/// stored record depends on is missing (`WorkoutRepository.missingSets`), and for at most `missingSetGrace` after it was
/// seen missing, that record's exercise is left as is: neither its records nor its marks are rewritten, so as not to
/// remove that record nor to base a false one on what has already arrived. The import that brings the set restarts the
/// recompute (`DataChangeObserver`). After the delay, the set is considered lost and the exercise is recomputed on what is there.
public final class RecordsService: Sendable {
    /// How long a missing set is awaited.
    public static let missingSetGrace: TimeInterval = 30 * 86_400

    private let workouts: any WorkoutRepository
    private let records: any PersonalRecordRepository
    private let userExercises: any UserExerciseRepository
    private let library: ContentLibrary
    private let now: @Sendable () -> Date
    private let missingSets: any MissingSetLog
    private let queue = SerialTaskQueue()

    /// `missingSets`: since when each missing set has been awaited; the app keeps it in its preferences.
    public init(workouts: any WorkoutRepository, records: any PersonalRecordRepository, userExercises: any UserExerciseRepository,
                library: ContentLibrary, now: @escaping @Sendable () -> Date,
                missingSets: any MissingSetLog = InMemoryMissingSetLog()) {
        self.workouts = workouts
        self.records = records
        self.userExercises = userExercises
        self.library = library
        self.now = now
        self.missingSets = missingSets
    }

    /// Replaces the records with those of the history, then re-saves only the completed or abandoned sessions with a set
    /// that gains or loses its record mark. Returns the number of records.
    public func recomputeAll() async throws -> Int {
        try await queue.run { try await self.recompute(only: nil) }
    }

    /// The same recompute for these `exercises` only, when a session is added (#214): an exercise's records depend only on
    /// the sessions that contain it, read here without the rest of the history. The records and marks of the other exercises
    /// are not touched: the result is that of `recomputeAll` as long as they were up to date, which import, deletion and
    /// correction guarantee, since they recompute everything. Returns the number of records of these exercises.
    public func recompute(exercises: Set<ExerciseReference>) async throws -> Int {
        guard !exercises.isEmpty else { return 0 }
        return try await queue.run { try await self.recompute(only: exercises) }
    }

    /// `exercises`: the exercises recomputed, `nil` for all. A session read for one exercise also carries the sets of the
    /// others, whose history is then incomplete: their records and marks are left out of the result. The exercises whose
    /// history is still arriving keep their records and their marks.
    private func recompute(only exercises: Set<ExerciseReference>?) async throws -> Int {
        let sessions = if let exercises {
            try await workouts.sessions(containing: exercises, from: .distantPast, to: .distantFuture)
        } else {
            try await workouts.sessions(from: .distantPast, to: .distantFuture)
        }
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let now = now()
        let result = RecordBook.compute(sessions: sessions, loadKind: directory.loadKind(of:), now: now)
        let stored = try await records.records(for: nil).filter { exercises?.contains($0.exercise) ?? true }
        let waiting = try await exercisesAwaitingTheirHistory(stored, pruning: exercises == nil, now: now)
        let touched: (ExerciseReference) -> Bool = { (exercises?.contains($0) ?? true) && !waiting.contains($0) }
        let kept = result.records.filter { touched($0.exercise) } + stored.filter { waiting.contains($0.exercise) }
        if let exercises {
            try await records.replace(with: kept, for: exercises)
        } else {
            try await records.replaceAll(with: kept)
        }
        for session in sessions where session.status == .completed || session.status == .abandoned {
            guard Self.marked(session, with: result.recordSetIDs, touching: touched) != session else { continue }
            // The marks are set on a copy reread just now: a change made during the calculation is not overwritten.
            guard let fresh = try await workouts.session(id: session.id) else { continue }
            var marked = Self.marked(fresh, with: result.recordSetIDs, touching: touched)
            guard marked != fresh else { continue }
            marked.updatedAt = now
            try await workouts.save(marked)
        }
        return kept.count
    }

    /// The exercises whose stored record is waiting for its set, seen missing for less than `missingSetGrace`. The log
    /// remembers the first time a set is seen missing; a full recompute (`pruning`) forgets those that have arrived or whose
    /// record is gone. A record with no set follows the common rule.
    private func exercisesAwaitingTheirHistory(_ stored: [PersonalRecord], pruning: Bool,
                                               now: Date) async throws -> Set<ExerciseReference> {
        let missing = try await workouts.missingSets(among: Set(stored.compactMap(\.setID)))
        var log = missingSets.firstSeen()
        if pruning { log = log.filter { missing.contains($0.key) } }
        for id in missing where log[id] == nil { log[id] = now }
        if log != missingSets.firstSeen() { missingSets.setFirstSeen(log) }
        return Set(stored.filter { record in
            guard let id = record.setID, missing.contains(id), let since = log[id] else { return false }
            return now.timeIntervalSince(since) < Self.missingSetGrace
        }.map(\.exercise))
    }

    private static func marked(_ session: WorkoutSession, with recordSetIDs: Set<UUID>,
                               touching touched: (ExerciseReference) -> Bool) -> WorkoutSession {
        var marked = session
        for index in marked.sets.indices where touched(marked.sets[index].exercise) {
            marked.sets[index].isPersonalRecord = recordSetIDs.contains(marked.sets[index].id)
        }
        return marked
    }
}
