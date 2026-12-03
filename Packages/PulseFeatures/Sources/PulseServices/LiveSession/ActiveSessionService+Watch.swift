import Foundation
import PulseDomain
import PulseWatchLink

/// La montre, seconde vue de la séance en direct (spec V2c §5.1 et §5.2) : un état construit par une fonction pure, publié au
/// départ, après chaque changement et à la fin. Une séance passée n'y arrive jamais.
extension ActiveSessionService {
    /// L'état de la montre (spec §5.2) ; `revision` est la date de l'enregistrement qui le produit. La charge vient de l'unité
    /// de l'app, les valeurs restent en kilogrammes.
    static func watchState(for session: LiveSession, revision: Date, ending: WatchSessionEnding? = nil) -> WatchSessionState {
        let rest = session.rest.map { WatchRest(startedAt: $0.startedAt, endsAt: $0.endsAt, nextSet: session.nextSetText) }
        return WatchSessionState(
            sessionID: session.id, revision: revision, title: session.title, startedAt: session.startedAt,
            lastActionAt: session.lastActionAt, current: session.watchSet, rest: rest, doneSets: session.doneWorkingSets,
            plannedSets: session.plannedWorkingSets, weightUnit: WatchWeightUnit(rawValue: PulseUnits.current.weightUnit.rawValue) ?? .kg,
            ending: ending)
    }

    /// L'état courant pour une demande de la montre ; `nil` sans séance en direct.
    public func watchState() async -> WatchSessionState? {
        let state = try? await queue.run { () async throws -> WatchSessionState? in
            guard let session = try await self.loadSession(), !session.isPastEntry else { return nil }
            return Self.watchState(for: session, revision: self.now())
        }
        return state ?? nil
    }

    /// Publie vers la montre ce qui a changé entre `old` et `new`, sans compter la révision.
    func publishToWatch(from old: LiveSession, to new: LiveSession) async {
        let state = Self.watchState(for: new, revision: now())
        guard Self.watchState(for: old, revision: state.revision) != state else { return }
        await watch.update(state)
    }

    /// La séance a pris fin (enregistrée ou abandonnée) : l'état final, puis plus de séance. Rien pour une séance passée.
    func endWatch(_ session: LiveSession, ending: WatchSessionEnding) async {
        guard !session.isPastEntry else { return }
        await watch.end(Self.watchState(for: session, revision: now(), ending: ending))
    }
}

extension LiveSession {
    /// La série que « Valider » de la Live Activity coche, avec ses valeurs effectives (modifiées, sinon proposées) et celles de
    /// la dernière série validée de l'exercice. `nil` quand toutes les séries sont faites.
    fileprivate var watchSet: WatchSet? {
        guard let next = nextSet(after: lastCheckedSet) else { return nil }
        let exercise = exercises[next.exerciseIndex]
        let set = exercise.sets[next.setIndex]
        let last = exercise.sets.filter { $0.completedAt != nil }
            .max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
        return WatchSet(
            setID: set.id, exerciseName: exercise.name, number: next.setIndex + 1, count: exercise.sets.count,
            kind: WatchSetKind(rawValue: set.setType.rawValue) ?? .working,
            load: WatchLoadKind(rawValue: exercise.loadKind.rawValue) ?? .external, tracksDuration: exercise.tracksDuration,
            weightKg: set.isEdited ? set.weightKg : set.proposed.weightKg,
            reps: set.isEdited ? set.reps : set.proposed.reps,
            durationSeconds: set.isEdited ? set.durationSeconds : set.proposed.durationSeconds,
            isEdited: set.isEdited, incrementKg: exercise.incrementKg,
            lastWeightKg: last?.weightKg, lastReps: last?.reps, lastDurationSeconds: last?.durationSeconds)
    }
}
