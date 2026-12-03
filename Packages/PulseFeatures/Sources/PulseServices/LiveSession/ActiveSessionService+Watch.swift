import Foundation
import PulseDomain
import PulseWatchLink
import Synchronization

/// La montre, seconde vue de la séance en direct (spec V2c §5.1 et §5.2) : un état construit par une fonction pure, publié au
/// départ, après chaque changement et à la fin. Une séance passée n'y arrive jamais. Ses commandes passent par la file du
/// service, comme l'écran de séance et la Live Activity.
extension ActiveSessionService {
    /// L'état de la montre (spec §5.2) ; `revision` est la date de publication, prise dans la file, strictement croissante
    /// (`nextWatchRevision()`). La charge vient de l'unité de l'app, les valeurs restent en kilogrammes.
    static func watchState(for session: LiveSession, revision: Date, ending: WatchSessionEnding? = nil) -> WatchSessionState {
        let rest = session.rest.map { WatchRest(startedAt: $0.startedAt, endsAt: $0.endsAt, nextSet: session.nextSetText) }
        return WatchSessionState(
            sessionID: session.id, revision: revision, title: session.title, startedAt: session.startedAt,
            lastActionAt: session.lastActionAt, current: session.watchSet, rest: rest, doneSets: session.doneWorkingSets,
            plannedSets: session.plannedWorkingSets, weightUnit: WatchWeightUnit(PulseUnits.current.weightUnit), ending: ending)
    }

    /// La révision du prochain état publié ou rendu à la montre, à appeler dans la file : l'heure, ou juste après la précédente
    /// si l'horloge a reculé ou si deux états tombent au même instant. La montre ignore un état qui n'est pas plus récent.
    func nextWatchRevision() -> Date {
        watchRevisions.next(at: now())
    }

    /// L'état courant pour une demande de la montre ; `nil` sans séance en direct (snapshot absent, illisible ou séance
    /// passée). Lève quand le snapshot ne se lit pas (magasin indisponible, iPhone pas encore déverrouillé) : ce n'est pas
    /// « aucune séance », qui ferait jeter à la montre sa séance HealthKit.
    public func watchState() async throws -> WatchSessionState? {
        try await queue.run { () async throws -> WatchSessionState? in
            guard let session = try await self.loadSession(), !session.isPastEntry else { return nil }
            return Self.watchState(for: session, revision: self.nextWatchRevision())
        }
    }

    /// Applique la commande dans la file, retient le statut HealthKit de la montre (`watchWorkoutBeganAt`), et rend l'état à
    /// jour (`nil` sans séance en direct). Une commande périmée ne change rien et rend l'état courant.
    ///
    /// Valider coche la série seulement si elle est encore la suivante, comme `validateFromActivity(set:)`, avec les valeurs
    /// envoyées, bornées ; si elles diffèrent de celles de la série, la modification et la validation font une seule écriture
    /// et une seule publication. −30 s, +30 s et Passer ne visent que le repos en cours. Une écriture ratée rend l'état
    /// enregistré, d'avant la commande. Lève quand le snapshot ne se lit pas, comme `watchState()`.
    public func applyFromWatch(_ command: WatchCommand, workout: WatchWorkoutStatus) async throws -> WatchSessionState? {
        try await queue.run { () async throws -> WatchSessionState? in
            guard let stored = try await self.loadSession(), !stored.isPastEntry else { return nil }
            let loaded = stored.remembering(workout)
            let now = self.now()
            if let changes = loaded.changes(for: command, now: now) {
                do {
                    let applied = try await self.apply(changes, to: loaded)
                    return Self.watchState(for: applied, revision: self.nextWatchRevision())
                } catch {
                    logger.failure("Commande de la montre non enregistrée", error)
                }
            }
            return await self.currentWatchState(stored: stored, loaded: loaded, now: now)
        }
    }

    /// Demande d'état : retient le statut HealthKit et rend l'état courant. Lève quand le snapshot ne se lit pas, comme
    /// `watchState()`.
    public func watchRequestedState(workout: WatchWorkoutStatus) async throws -> WatchSessionState? {
        try await queue.run { () async throws -> WatchSessionState? in
            guard let stored = try await self.loadSession(), !stored.isPastEntry else { return nil }
            return await self.currentWatchState(stored: stored, loaded: stored.remembering(workout), now: self.now())
        }
    }

    /// L'état rendu sans geste : le statut de la montre enregistré s'il change (sans toucher à `lastActionAt`, ce n'est pas un
    /// geste de séance ; un échec est ignoré, la prochaine commande le rejoindra), et un repos fini déjà retiré de l'état.
    private func currentWatchState(stored: LiveSession, loaded: LiveSession, now: Date) async -> WatchSessionState {
        if loaded != stored { try? await save(loaded, at: now) }
        var session = loaded
        session.clearRest(endedBy: now)
        return Self.watchState(for: session, revision: nextWatchRevision())
    }

    /// Publie vers la montre ce qui a changé entre `old` et `new`, sans compter la révision.
    func publishToWatch(from old: LiveSession, to new: LiveSession) async {
        guard Self.watchState(for: old, revision: .distantPast) != Self.watchState(for: new, revision: .distantPast) else { return }
        await watch.update(Self.watchState(for: new, revision: nextWatchRevision()))
    }

    /// La séance a pris fin (enregistrée ou abandonnée) : l'état final seul, qui porte la fin. Rien pour une séance passée.
    func endWatch(_ session: LiveSession, ending: WatchSessionEnding) async {
        guard !session.isPastEntry else { return }
        await watch.end(Self.watchState(for: session, revision: nextWatchRevision(), ending: ending))
    }
}

/// La dernière révision donnée à la montre. Elle vit dans le service, pas dans le snapshot : après une relance, la première
/// révision repart de l'heure.
final class WatchRevisionClock: Sendable {
    /// L'écart minimal entre deux révisions qui se suivent.
    static let step: TimeInterval = 0.001
    private let last = Mutex<Date?>(nil)

    func next(at now: Date) -> Date {
        last.withLock { last in
            let revision = last.map { max(now, $0.addingTimeInterval(Self.step)) } ?? now
            last = revision
            return revision
        }
    }
}

extension LiveSession {
    /// Au-delà de cette avance sur le début de la séance, la séance HealthKit de la montre en mesure une autre.
    static let watchWorkoutTolerance: TimeInterval = 60

    /// La séance avec le début de l'entraînement Santé de la montre, posé une seule fois. `.none` ne l'efface pas : une montre
    /// qui redémarre sans reprise ne réécrit pas l'histoire, la règle des 5 minutes tranche à la fin (spec §5.6). Un début de
    /// plus d'une minute avant la séance n'est pas retenu : c'est une séance HealthKit reprise après un plantage pendant une
    /// séance précédente, que la montre jettera (même marge que `WatchSessionModel.recoveredTolerance`).
    fileprivate func remembering(_ workout: WatchWorkoutStatus) -> LiveSession {
        guard case let .running(beganAt) = workout, watchWorkoutBeganAt == nil,
              beganAt >= startedAt.addingTimeInterval(-Self.watchWorkoutTolerance) else { return self }
        var session = self
        session.watchWorkoutBeganAt = beganAt
        return session
    }

    /// Les gestes d'une commande de la montre, ou `nil` pour une commande périmée ou refusée. Un repos fini à `now` ne se vise
    /// plus.
    fileprivate func changes(for command: WatchCommand, now: Date) -> [LiveSessionChange]? {
        switch command {
        case let .validate(setID, weightKg, reps, durationSeconds):
            return validation(of: setID, weightKg: weightKg, reps: reps, durationSeconds: durationSeconds)
        case let .restMinus30(restStartedAt):
            return aimsAtRest(restStartedAt, now: now) ? [.restMinus30] : nil
        case let .restPlus30(restStartedAt):
            return aimsAtRest(restStartedAt, now: now) ? [.restPlus30] : nil
        case let .skipRest(restStartedAt):
            return aimsAtRest(restStartedAt, now: now) ? [.skipRest] : nil
        }
    }

    private func aimsAtRest(_ startedAt: Date, now: Date) -> Bool {
        var session = self
        session.clearRest(endedBy: now)
        return session.rest.map { $0.startedAt.isSameWatchInstant(as: startedAt) } ?? false
    }

    /// Valider `setID` s'il est encore la série suivante, avec les valeurs de la montre bornées : la modification des valeurs
    /// qui diffèrent de celles de la série, puis la validation. `nil` si la série n'est plus la suivante, ou s'il manque une
    /// valeur (charge d'un exercice à charge externe, répétitions ou durée).
    private func validation(of setID: UUID, weightKg: Double?, reps: Int?, durationSeconds: Int?) -> [LiveSessionChange]? {
        guard let upcoming = upcomingSet, upcoming.set.id == setID else { return nil }
        let (exercise, set) = upcoming
        let sent = LiveSetValues(watch: weightKg, reps: reps, durationSeconds: durationSeconds, load: exercise.loadKind)
        guard exercise.validates(sent) else { return nil }
        let current = set.effectiveValues.withBallast(for: exercise.loadKind)
        let validate = LiveSessionChange.validate(exercise: exercise.id, set: set.id)
        guard sent != current else { return [validate] }
        let edit = LiveSessionChange.edit(
            exercise: exercise.id, set: set.id,
            weightKg: sent.weightKg == current.weightKg ? nil : .some(sent.weightKg),
            reps: sent.reps == current.reps ? nil : .some(sent.reps),
            durationSeconds: sent.durationSeconds == current.durationSeconds ? nil : .some(sent.durationSeconds))
        return [edit, validate]
    }
}

extension LiveSetValues {
    /// Les valeurs envoyées par la montre, bornées comme à l'écran de séance (spec §5.1) : charge ≥ 0, répétitions de 1 à 100,
    /// durée de 5 s à 10 min.
    fileprivate init(watch weightKg: Double?, reps: Int?, durationSeconds: Int?, load: LoadKind) {
        self.init(weightKg: weightKg.flatMap { $0.isFinite ? max(0, $0) : nil },
                  reps: reps.map { $0.clamped(to: WatchCrownStepper.repsRange) },
                  durationSeconds: durationSeconds.map { $0.clamped(to: WatchCrownStepper.durationRange) })
        self = withBallast(for: load)
    }

    /// Sans charge, un exercice au poids du corps ou assisté porte 0 kg de lest : les deux se valent.
    fileprivate func withBallast(for load: LoadKind) -> LiveSetValues {
        guard load != .external, weightKg == nil else { return self }
        var values = self
        values.weightKg = 0
        return values
    }
}

extension Date {
    /// Vrai quand une date renvoyée par la montre désigne cet instant : à la demi-milliseconde près, au cas où le trajet
    /// l'arrondirait. Deux repos lancés dans la même demi-milliseconde ne se distinguent pas : deux gestes ne vont pas si vite.
    fileprivate func isSameWatchInstant(as other: Date) -> Bool {
        abs(timeIntervalSince(other)) < 0.000_5
    }
}

extension Int {
    fileprivate func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

extension LiveSession {
    /// La série que la montre affiche, avec ses valeurs effectives (modifiées, sinon proposées) et celles de la dernière série
    /// validée de l'exercice. `nil` quand toutes les séries sont faites.
    fileprivate var watchSet: WatchSet? {
        guard let next = nextSet(after: lastCheckedSet) else { return nil }
        let exercise = exercises[next.exerciseIndex]
        let set = exercise.sets[next.setIndex]
        let last = exercise.sets.filter { $0.completedAt != nil }
            .max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
        let values = set.effectiveValues
        return WatchSet(
            setID: set.id, exerciseName: exercise.name, number: next.setIndex + 1, count: exercise.sets.count,
            kind: WatchSetKind(set.setType), load: WatchLoadKind(exercise.loadKind), tracksDuration: exercise.tracksDuration,
            weightKg: values.weightKg, reps: values.reps, durationSeconds: values.durationSeconds,
            isEdited: set.isEdited, incrementKg: exercise.incrementKg,
            lastWeightKg: last?.weightKg, lastReps: last?.reps, lastDurationSeconds: last?.durationSeconds)
    }
}

extension WatchSetKind {
    fileprivate init(_ type: SetType) {
        switch type {
        case .warmup: self = .warmup
        case .working: self = .working
        case .drop: self = .drop
        case .failure: self = .failure
        }
    }
}

extension WatchLoadKind {
    fileprivate init(_ kind: LoadKind) {
        switch kind {
        case .external: self = .external
        case .bodyweight: self = .bodyweight
        case .assisted: self = .assisted
        }
    }
}

extension WatchWeightUnit {
    fileprivate init(_ unit: WeightUnit) {
        switch unit {
        case .kg: self = .kg
        case .lb: self = .lb
        }
    }
}
