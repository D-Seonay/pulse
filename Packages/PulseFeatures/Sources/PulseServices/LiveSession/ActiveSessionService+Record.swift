import Foundation
import PulseDomain
import PulseRecoveryEngine

extension ActiveSessionService {
    /// Vrai quand la série validée `setID` bat un record de son exercice, avec la règle du récap (`RecordBook`) : charge max,
    /// 1RM estimé ou répétitions à une charge déjà faite, sur l'historique enregistré avant la séance. Le premier passage d'un
    /// exercice fonde ses records sans en battre ; un échauffement n'en bat jamais. Faux pour une séance saisie après coup, et
    /// quand l'historique ne se lit pas : le son des records n'est qu'un plus.
    ///
    /// Lu hors de la file des changements : il ne fait que lire, et la séance passée est celle que l'écran vient de recevoir.
    /// L'historique de l'exercice est lu à la première série validée de la séance, puis gardé.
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

    /// L'historique de l'exercice avant la séance, sans elle : lu à la première série validée, puis gardé (#291) au plus
    /// `recordHistoryLifetime`, pour qu'une séance importée ou modifiée pendant une longue séance compte ensuite. Vidé à la fin de
    /// la séance. Une lecture qui échoue n'est pas gardée : la série suivante retente.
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

    /// Vide l'historique gardé par le son des records : la séance est finie.
    func forgetRecordHistory() {
        recordHistory.withLock { $0 = RecordHistoryCache() }
    }

    /// Le calcul de `beatsRecord(set:in:)`, sur les seules séries de l'exercice : les autres ne changent rien à ses records.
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

/// L'historique gardé par le son des records, pour une seule séance : une autre séance le remplace.
struct RecordHistoryCache: Sendable {
    private var sessionID: UUID?
    private var byExercise: [ExerciseReference: (readAt: Date, history: [WorkoutSession])] = [:]

    var isEmpty: Bool { byExercise.isEmpty }

    /// L'historique gardé, s'il est de cette séance et lu il y a moins de `lifetime`.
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
