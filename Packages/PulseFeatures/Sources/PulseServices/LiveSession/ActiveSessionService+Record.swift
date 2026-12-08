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
    public func beatsRecord(set setID: UUID, in session: LiveSession) async -> Bool {
        guard !session.isPastEntry,
              let exercise = session.exercises.first(where: { exercise in
                  exercise.sets.contains { $0.id == setID && $0.completedAt != nil }
              }) else { return false }
        let now = now()
        let draft = session.workoutSession(status: .completed, endedAt: now, overallRPE: nil, note: nil, savedAt: now)
        guard let history = try? await workouts
            .sessions(containing: [exercise.exercise], from: .distantPast, to: session.historyLimit) else { return false }
        return Self.beatsRecord(set: setID, of: exercise.exercise, loadKind: exercise.loadKind, draft: draft,
                                history: history.filter { $0.id != session.id })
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
