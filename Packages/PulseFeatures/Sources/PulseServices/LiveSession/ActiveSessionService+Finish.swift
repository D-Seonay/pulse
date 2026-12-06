import Foundation
import PulseDomain
import PulseWatchLink

/// La fin de la séance (spec M4 §14.6, §16, §17) : le récap, l'enregistrement de la `WorkoutSession`, l'abandon, la séance
/// oubliée et le ménage après une suppression totale. Chaque méthode tient dans une seule opération de la file et n'appelle
/// que les aides internes : `current()`, `apply(_:)` ou `start(_:)`, qui passent par la file, l'attendraient sans fin.
extension ActiveSessionService {
    /// Au-delà de cet écart entre la dernière action et maintenant, la séance est tenue pour oubliée.
    public static let forgottenAfter: TimeInterval = 3 * 3_600

    /// Pour une séance laissée ouverte plus de 3 h sans action, l'heure de fin proposée : la dernière série validée plus son
    /// repos, ou la dernière action sans série validée. `nil` sinon, sans séance lisible, ou pour une séance passée, qui a sa
    /// fin.
    public func suggestedEnd() async -> Date? {
        let suggested = try? await queue.run { () async throws -> Date? in
            guard let session = try await self.loadSession(), !session.isPastEntry,
                  self.now().timeIntervalSince(session.lastActionAt) > Self.forgottenAfter else { return nil }
            return session.lastValidatedSetEnd ?? session.lastActionAt
        }
        return suggested ?? nil
    }

    /// Le bilan de la séance si elle finissait à `endedAt`.
    public func recap(endedAt: Date) async throws -> SessionRecap {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            let draft = session.workoutSession(status: .completed, endedAt: endedAt, overallRPE: nil, note: nil,
                                               savedAt: self.now())
            // Une séance déjà écrite par un `finish` dont la suite a échoué ne compte pas deux fois. Une séance passée se compare
            // à ce qui la précède : records battus et ratio aigu / chronique de ce jour-là.
            let history = try await self.workouts.sessions(from: .distantPast, to: session.historyLimit)
                .filter { $0.id != session.id }
            let directory = ExerciseDirectory(library: self.library,
                                              userExercises: try await self.userExercises.all(includeArchived: true))
            // Le genre de charge de la séance en cours prime : il a été lu à l'ajout de l'exercice.
            let loadKinds = Dictionary(session.exercises.map { ($0.exercise, $0.loadKind) }, uniquingKeysWith: { first, _ in first })
            let profile = try? await self.profiles.load()
            let load = LoadHistory(sessions: history, onboardingCompletedAt: profile?.onboardingCompletedAt,
                                   endedAt: endedAt, calendar: self.calendar)
            let goals = Dictionary(session.exercises.compactMap { exercise in exercise.longTermGoal.map { (exercise.exercise, $0) } },
                                   uniquingKeysWith: { first, _ in first })
            return SessionRecap.make(draft: draft, history: history, directory: directory,
                                     loadKind: { loadKinds[$0] ?? directory.loadKind(of: $0) }, load: load, profile: profile,
                                     longTermGoals: goals)
        }
    }

    /// Enregistre la séance terminée avec ses seules séries validées, recalcule les records, efface le snapshot, termine la
    /// Live Activity et annule la notification de repos, puis écrit l'entraînement dans Apple Santé si c'est permis. Quand
    /// la montre a mesuré toute la séance, c'est elle qui l'écrit : la passation est notée avant que la fin lui parte, et
    /// l'iPhone n'écrit rien (spec V2c §5.6). Sinon l'iPhone écrit dans la file de la passation, où le compte rendu de la
    /// montre attend la fin de son écriture. La `WorkoutSession` garde l'identifiant de la séance en cours : si l'écriture
    /// échoue, l'erreur remonte, le snapshot reste, et un nouvel appel réécrit la même séance sans doublon. Apple Santé ne
    /// retient jamais la séance.
    ///
    /// Sans aucune série validée, rien n'est écrit, ni dans l'historique ni dans Apple Santé : `nothingValidated` remonte et la
    /// séance reste en cours, à abandonner (issue #205).
    public func finish(overallRPE: Int, note: String?, endedAt: Date) async throws -> WorkoutSession {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            guard session.hasValidatedSet else { throw ActiveSessionError.nothingValidated }
            let saved = try await self.write(session.workoutSession(status: .completed, endedAt: endedAt,
                                                                     overallRPE: overallRPE, note: note, savedAt: self.now()))
            let delegated = self.handoff?.delegatesToWatch(saved, watchWorkoutBeganAt: session.watchWorkoutBeganAt) ?? false
            try await self.clearSession(ending: (session, .finished(endedAt: endedAt)))
            if delegated { return saved }
            if let handoff = self.handoff { return await handoff.export(saved) }
            return await self.health?.export(saved) ?? saved
        }
    }

    /// Le nombre de séances de musculation Pulse terminées, pour la demande de note (les séances importées ne comptent pas) ;
    /// 0 si la lecture échoue.
    public func completedSessionCount() async -> Int {
        (try? await workouts.completedPulseSessionCount(kind: .strength)) ?? 0
    }

    /// Ce que Pulse peut écrire dans Apple Santé ; `unavailable` sans Apple Santé.
    public func healthAccess() async -> HealthWriteAccess {
        await health?.access() ?? .unavailable
    }

    /// La demande d'écriture système, après l'écran d'explication du récap.
    public func requestHealthAccess() async -> HealthWriteAccess {
        await health?.requestAccess() ?? .unavailable
    }

    /// Enregistre la séance abandonnée avec ses séries validées, sans RPE, puis fait le même ménage que `finish`. Sans série
    /// validée, rien n'est enregistré. Un snapshot illisible est effacé de même : la séance rendue n'a alors aucune série.
    /// Abandonner une séance passée annule la saisie : rien n'est enregistré **(choix du constructeur)**. Quand rien n'est
    /// enregistré, les photos prises sous l'identifiant de la séance sont effacées.
    public func abandon(endedAt: Date) async throws -> WorkoutSession {
        try await queue.run {
            guard let snapshot = try await self.store.load() else { throw ActiveSessionError.noSession }
            guard let session = LiveSession.decode(snapshot.payload) else {
                try await self.store.clear()
                await self.activity.endAll(except: nil)
                await self.restNotifier.cancelRestEnd()
                await self.watch.end(nil)
                await self.discardPhotos(of: snapshot.id)
                return WorkoutSession(id: snapshot.id, startedAt: snapshot.startedAt, endedAt: endedAt, kind: .strength,
                                      source: .pulse, status: .abandoned, title: "", createdAt: self.now(), updatedAt: self.now())
            }
            var abandoned = session.workoutSession(status: .abandoned, endedAt: endedAt, overallRPE: nil, note: nil,
                                                   savedAt: self.now())
            if !abandoned.sets.isEmpty, !session.isPastEntry {
                abandoned = try await self.write(abandoned)
            } else {
                await self.discardPhotos(of: session.id)
            }
            try await self.clearSession(ending: (session, .abandoned))
            return abandoned
        }
    }

    /// Après une suppression totale : efface le snapshot s'il en reste un, termine toutes les Live Activities de séance et
    /// annule la notification de repos, sans rien enregistrer.
    public func discardAfterErase() async {
        _ = try? await queue.run {
            try? await self.store.clear()
            await self.activity.endAll(except: nil)
            await self.restNotifier.cancelRestEnd()
            await self.watch.end(nil)
        }
    }

    /// Écrit la séance, puis recalcule les records. Rend la séance relue, avec ses marques de record.
    private func write(_ session: WorkoutSession) async throws -> WorkoutSession {
        try await workouts.save(session)
        // Un recalcul raté ne retient pas la séance : le prochain recalcul (import, suppression, séance) posera les marques.
        _ = try? await records.recomputeAll()
        return (try? await workouts.session(id: session.id)) ?? session
    }

    /// Efface les photos d'une séance qui n'est pas enregistrée. Un échec est ignoré : sans séance, ces photos sont des
    /// orphelines que personne ne lit, et il ne doit pas empêcher d'abandonner.
    private func discardPhotos(of sessionID: UUID) async {
        try? await sessionPhotos?.deleteAll(sessionID: sessionID)
    }

    /// Efface le snapshot, termine la Live Activity, annule la notification de repos, puis envoie à la montre l'état final avec
    /// l'issue de la séance. Le service des séances passées n'en a pas : ses doublures muettes ignorent ces appels.
    private func clearSession(ending: (session: LiveSession, ending: WatchSessionEnding)) async throws {
        try await store.clear()
        await activity.end()
        await restNotifier.cancelRestEnd()
        await endWatch(ending.session, ending: ending.ending)
    }
}

extension LiveSession {
    /// La fin du repos de la série validée la dernière : 60 s pour un échauffement, le repos de son exercice sinon.
    var lastValidatedSetEnd: Date? {
        let validated = exercises.flatMap { exercise in
            exercise.sets.compactMap { set in set.completedAt.map { (completedAt: $0, set: set, exercise: exercise) } }
        }
        guard let last = validated.max(by: { $0.completedAt < $1.completedAt }) else { return nil }
        return last.completedAt.addingTimeInterval(last.set.setType == .warmup
            ? ActiveSessionService.warmUpRestSeconds : TimeInterval(last.exercise.restSeconds))
    }

    /// La séance telle qu'elle s'enregistre : séries validées seulement, numérotées de 0 à n − 1 dans l'ordre de la séance,
    /// avec l'objectif figé au lancement pour prévu (rien au premier passage, sur une série ajoutée ni sur un échauffement)
    /// et la saisie pour réalisé ; durée arrondie à la minute. Les séries d'une séance passée, validées au moment de la
    /// saisie, prennent des heures réparties sur la séance, dans l'ordre de leur validation.
    func workoutSession(status: SessionStatus, endedAt: Date, overallRPE: Int?, note: String?, savedAt: Date) -> WorkoutSession {
        let completedAt = isPastEntry ? spreadCompletions(until: endedAt) : [:]
        var sets: [WorkoutSet] = []
        for exercise in exercises {
            for set in exercise.sets where set.completedAt != nil {
                sets.append(WorkoutSet(
                    id: set.id, order: sets.count, exercise: exercise.exercise, exerciseName: exercise.name, setType: set.setType,
                    supersetGroup: exercise.supersetGroup, plannedWeightKg: set.goal?.weightKg, plannedReps: set.goal?.reps,
                    actualWeightKg: set.weightKg, actualReps: set.reps, durationSeconds: set.durationSeconds, rpe: set.rpe,
                    restSeconds: exercise.restSeconds, completedAt: completedAt[set.id] ?? set.completedAt,
                    replacedExercise: exercise.replacedExercise,
                    replacementReason: exercise.replacementReason))
            }
        }
        let notes = exercises.compactMap { exercise in
            exercise.note.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
                .map { ExerciseNote(exercise: exercise.exercise, text: $0) }
        }
        let minutes = (max(0, endedAt.timeIntervalSince(startedAt)) / 60).rounded()
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        return WorkoutSession(
            id: id, startedAt: startedAt, endedAt: endedAt, kind: .strength, source: .pulse, status: status, programID: programID,
            routineDayID: routineDayID, title: title, appliedAdjustments: appliedAdjustments,
            refusedAdjustments: refusedAdjustments, overallRPE: overallRPE.map(Double.init),
            note: trimmedNote?.isEmpty == false ? trimmedNote : nil, tonnageKg: tonnageKg, durationMinutes: minutes,
            exerciseNotes: notes, sets: sets, createdAt: savedAt, updatedAt: savedAt)
    }

    /// Les heures des séries validées, réparties à intervalles égaux entre le début et `endedAt` : la dernière finit la séance.
    func spreadCompletions(until endedAt: Date) -> [UUID: Date] {
        let validated = exercises.flatMap(\.sets).compactMap { set in set.completedAt.map { (id: set.id, at: $0) } }
            .sorted { $0.at < $1.at }
        let step = max(0, endedAt.timeIntervalSince(startedAt)) / Double(max(1, validated.count))
        return Dictionary(validated.enumerated().map { index, set in
            (set.id, startedAt.addingTimeInterval(step * Double(index + 1)))
        }, uniquingKeysWith: { first, _ in first })
    }
}
