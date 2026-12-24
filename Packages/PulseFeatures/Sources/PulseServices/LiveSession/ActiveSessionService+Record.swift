import Foundation
import PulseDomain
import PulseRecoveryEngine

extension ActiveSessionService {
    /// True when the validated set `setID` beats a record of its exercise, with the recap's rule (`RecordBook`): max load,
    /// estimated 1RM or reps at a load already done, on the history saved before the session. The first run of an
    /// exercise sets its records without beating any; a warm-up never beats one. False for a session entered after the fact, and
    /// when the history cannot be read: the record sound is only a bonus.
    ///
    /// Read outside the change queue: it only reads, and the past session is the one the screen just received.
    /// The exercise history is read at the first validated set of the session, then kept.
    public func beatsRecord(set setID: UUID, in session: LiveSession) async -> Bool {
        guard !session.isPastEntry,
              let exercise = session.exercises.first(where: { exercise in
                  exercise.sets.contains { $0.id == setID && $0.completedAt != nil }
              }) else { return false }
        let now = now()
        let draft = session.workoutSession(status: .completed, endedAt: now, overallRPE: nil, note: nil, savedAt: now)
        guard let history = await recordHistory(of: exercise.exercise, in: session) else { return false }
        return Self.beatsRecord(set: setID, of: exercise.exercise, loadKind: exercise.loadKind, draft: draft, history: history)
    }

    /// The exercise history before the session, without it: read at the first validated set, then kept (#291) for at most
    /// `recordHistoryLifetime`, so that a session imported or edited during a long session counts afterward. Cleared at the end of
    /// the session. A read that fails is not kept: the next set retries.
    private func recordHistory(of exercise: ExerciseReference, in session: LiveSession) async -> [WorkoutSession]? {
        let now = now()
        if let kept = recordHistory.withLock({
            $0.history(of: exercise, session: session.id, now: now, lifetime: Self.recordHistoryLifetime)
        }) { return kept }
        guard let read = try? await workouts.sessions(containing: [exercise], from: .distantPast, to: session.historyLimit)
        else { return nil }
        let history = read.filter { $0.id != session.id }
        recordHistory.withLock { $0.keep(history, of: exercise, session: session.id, readAt: now) }
        return history
    }

    /// Clears the history kept by the record sound: the session is over.
    func forgetRecordHistory() {
        recordHistory.withLock { $0 = RecordHistoryCache() }
    }

    /// The computation of `beatsRecord(set:in:)`, on the exercise's sets only: the others change nothing to its records.
    static func beatsRecord(set setID: UUID, of exercise: ExerciseReference, loadKind: LoadKind, draft: WorkoutSession,
                            history: [WorkoutSession]) -> Bool {
        let sessions = (history + [draft]).map { session in
            var only = session
            only.sets = session.sets.filter { $0.exercise == exercise }
            return only
        }
        return RecordBook.compute(sessions: sessions, loadKind: { _ in loadKind }, now: draft.updatedAt)
            .recordSetIDs.contains(setID)
    }
}

/// The history kept by the record sound, for a single session: another session replaces it.
struct RecordHistoryCache: Sendable {
    private var sessionID: UUID?
    private var byExercise: [ExerciseReference: (readAt: Date, history: [WorkoutSession])] = [:]

    var isEmpty: Bool { byExercise.isEmpty }

    /// The history kept, if it is from this session and read less than `lifetime` ago.
    func history(of exercise: ExerciseReference, session: UUID, now: Date, lifetime: TimeInterval) -> [WorkoutSession]? {
        guard sessionID == session, let kept = byExercise[exercise], now.timeIntervalSince(kept.readAt) < lifetime else {
            return nil
        }
        return kept.history
    }

    mutating func keep(_ history: [WorkoutSession], of exercise: ExerciseReference, session: UUID, readAt: Date) {
        if sessionID != session {
            sessionID = session
            byExercise = [:]
        }
        byExercise[exercise] = (readAt, history)
    }
}
