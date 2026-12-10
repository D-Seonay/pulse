import Foundation
import PulseDomain
import SwiftData

@ModelActor
public actor SwiftDataWorkoutRepository: WorkoutRepository {
    /// Fusionne les séances Pulse (magasin synchronisé) et les séances importées d'Apple Health (magasin local).
    /// Les courses Pulse retrouvent leur FC et leur RPE estimé dans le résumé local.
    public func sessions(from: Date, to: Date) throws -> [WorkoutSession] {
        try read(from: from, to: to) { $0.toDomain() }
    }

    /// Les mêmes séances sans leurs séries : la relation `sets` n'est jamais touchée, aucune série n'est chargée (#214).
    public func sessionHeaders(from: Date, to: Date) throws -> [WorkoutSession] {
        try read(from: from, to: to) { $0.toHeader() }
    }

    private func read(from: Date, to: Date, _ domain: (StoredWorkoutSession) -> WorkoutSession) throws -> [WorkoutSession] {
        let rows = try modelContext.fetch(FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.deletedAt == nil && $0.startedAt >= from && $0.startedAt < to }))
        let synced = try RunHealthSummaryJoin.fill(rows.map(domain), in: modelContext)
        let imported = try modelContext.fetch(FetchDescriptor<StoredImportedWorkout>(
            predicate: #Predicate { $0.deletedAt == nil && $0.startedAt >= from && $0.startedAt < to })).map { $0.toDomain() }
        return (synced + imported).sorted { ($0.startedAt, $0.createdAt) < ($1.startedAt, $1.createdAt) }
    }

    /// Part des séries de ces exercices, puis de leurs séances : aucune autre séance n'est chargée (#214). Les séances
    /// importées d'Apple Santé n'ont pas de série. La date reste hors du prédicat, comme dans `lastSets`.
    public func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) throws -> [WorkoutSession] {
        // Une série dont les colonnes d'exercice sont illisibles se lit `.content(id: "")` : aucune colonne ne la retrouve.
        guard !exercises.contains(.content(id: "")) else {
            return try sessions(from: from, to: to).filter { session in session.sets.contains { exercises.contains($0.exercise) } }
        }
        var found: [PersistentIdentifier: StoredWorkoutSession] = [:]
        for exercise in exercises {
            let contentID = exercise.contentID
            let userID = exercise.userID
            let descriptor = FetchDescriptor<StoredWorkoutSet>(predicate: #Predicate {
                $0.deletedAt == nil && $0.contentExerciseID == contentID && $0.userExerciseID == userID
                    && $0.session != nil && $0.session?.deletedAt == nil
            })
            for stored in try modelContext.fetch(descriptor) {
                guard let session = stored.session, session.startedAt >= from, session.startedAt < to else { continue }
                found[session.persistentModelID] = session
            }
        }
        return try RunHealthSummaryJoin.fill(found.values.map { $0.toDomain() }, in: modelContext)
            .sorted { ($0.startedAt, $0.createdAt) < ($1.startedAt, $1.createdAt) }
    }

    public func session(id: UUID) throws -> WorkoutSession? {
        if let synced = try modelContext.first(StoredWorkoutSession.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            return try RunHealthSummaryJoin.fill([synced.toDomain()], in: modelContext).first
        }
        return try modelContext.first(StoredImportedWorkout.self, where: #Predicate { $0.id == id && $0.deletedAt == nil })?.toDomain()
    }

    /// Une requête de comptage sur le magasin synchronisé, où vivent toutes les séances Pulse.
    public func completedPulseSessionCount(kind: SessionKind) throws -> Int {
        let completed = SessionStatus.completed.rawValue
        let pulse = SessionSource.pulse.rawValue
        let kindValue = kind.rawValue
        return try modelContext.fetchCount(FetchDescriptor<StoredWorkoutSession>(predicate: #Predicate {
            $0.deletedAt == nil && $0.status == completed && $0.source == pulse && $0.kind == kindValue
        }))
    }

    /// Une seule ligne lue, la plus ancienne du magasin synchronisé : les séances importées d'Apple Health vivent dans le
    /// magasin local et ne comptent pas.
    public func oldestRecordedStart() throws -> Date? {
        let health = SessionSource.appleHealth.rawValue
        var descriptor = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.deletedAt == nil && $0.source != health }, sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.startedAt
    }

    /// Deux lignes lues au plus : la plus ancienne d'avant `date`, ou la suivante quand la plus ancienne est `excluded`.
    public func oldestRecordedStart(before date: Date, excluding excluded: UUID?) throws -> Date? {
        let health = SessionSource.appleHealth.rawValue
        var descriptor = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.deletedAt == nil && $0.source != health && $0.startedAt < date },
            sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = 2
        return try modelContext.fetch(descriptor).first { $0.id != excluded }?.startedAt
    }

    /// Une séance importée d'Apple Health (`source == .appleHealth`) va dans le magasin local, les autres dans le magasin synchronisé.
    /// Si la même séance existe dans l'autre magasin (changement de source), elle y est supprimée dans le même `save()`.
    /// Une course Pulse écrit sa FC et son RPE estimé dans le résumé local et `nil` dans le magasin synchronisé (frontière M8).
    public func save(_ session: WorkoutSession) throws {
        var stamped = try RunHealthSummaryJoin.store(session, in: modelContext)
        stamped.updatedAt = Date()
        let id = session.id
        if session.source == .appleHealth {
            if let other = try modelContext.first(StoredWorkoutSession.self, where: #Predicate { $0.id == id }) {
                modelContext.delete(other)
                // Ses séries partent sans laisser de ligne : leurs records partent avec elles, au lieu d'être attendus (#275).
                try markRecordsDeleted(sessionID: id, at: stamped.updatedAt)
            }
            if let existing = try modelContext.first(StoredImportedWorkout.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
                existing.apply(stamped)
            } else {
                modelContext.insert(StoredImportedWorkout(stamped))
            }
        } else {
            if let other = try modelContext.first(StoredImportedWorkout.self, where: #Predicate { $0.id == id }) {
                modelContext.delete(other)
            }
            if let existing = try modelContext.first(StoredWorkoutSession.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
                existing.apply(stamped)
            } else {
                modelContext.insert(StoredWorkoutSession(stamped))
            }
        }
        try modelContext.saveOrRollback()
    }

    private func markRecordsDeleted(sessionID: UUID, at date: Date) throws {
        let records = try modelContext.fetch(FetchDescriptor<StoredPersonalRecord>(
            predicate: #Predicate { $0.sessionID == sessionID && $0.deletedAt == nil }))
        for record in records {
            record.deletedAt = date
            record.updatedAt = date
        }
    }

    /// Les séries supprimées gardent leur ligne (suppression logique) : seule une série jamais arrivée n'en a pas. Une série
    /// arrivée avant sa séance n'est pas encore rattachée à elle.
    public func missingSets(among ids: Set<UUID>) throws -> Set<UUID> {
        guard !ids.isEmpty else { return [] }
        let wanted = Array(ids)
        let present = try modelContext.fetch(FetchDescriptor<StoredWorkoutSet>(predicate: #Predicate { wanted.contains($0.id) }))
            .filter { $0.session != nil }.map(\.id)
        return ids.subtracting(present)
    }

    /// Une séance Pulse emporte son résumé cardio local, son tracé et ses photos (suppression logique, comme la séance).
    public func delete(id: UUID) throws {
        let now = Date()
        if let stored = try modelContext.first(StoredWorkoutSession.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            stored.deletedAt = now
            stored.updatedAt = now
            for set in stored.sets ?? [] where set.deletedAt == nil {
                set.deletedAt = now
            }
            try RunHealthSummaryJoin.remove(sessionID: id, in: modelContext)
            try modelContext.markRunTracksDeleted(sessionID: id, at: now)
            try modelContext.markSessionPhotosDeleted(sessionID: id, at: now)
        } else if let imported = try modelContext.first(StoredImportedWorkout.self,
                                                        where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            imported.deletedAt = now
            imported.updatedAt = now
        } else {
            return
        }
        try modelContext.saveOrRollback()
    }

    /// Séries hors échauffement de la dernière séance terminée ou abandonnée contenant l'exercice et commencée avant `date`,
    /// dans l'ordre. Une séance qui ne contient que des échauffements de l'exercice est ignorée, une séance faite en décharge
    /// appliquée aussi : ses charges baissées ne sont pas une référence.
    /// Lit les séries de l'exercice (et non chaque séance) : seules les séries à retenir deviennent des valeurs du domaine.
    public func lastSets(for exercise: ExerciseReference, startedBefore date: Date) throws -> [WorkoutSet] {
        let contentID = exercise.contentID
        let userID = exercise.userID
        let inProgress = SessionStatus.inProgress.rawValue
        let warmup = SetType.warmup.rawValue
        let descriptor = FetchDescriptor<StoredWorkoutSet>(predicate: #Predicate {
            $0.deletedAt == nil && $0.setType != warmup && $0.contentExerciseID == contentID && $0.userExerciseID == userID
                && $0.session != nil && $0.session?.deletedAt == nil && $0.session?.status != inProgress
        })
        // La date reste hors du prédicat, qui la comparerait à une relation optionnelle : les séries sont déjà celles d'un exercice.
        let candidates = try modelContext.fetch(descriptor).compactMap { stored in
            stored.session.flatMap { $0.startedAt < date ? (session: $0, set: stored) : nil }
        }
        // De la plus récente à la plus ancienne : les ajustements ne sont décodés que jusqu'à la première séance hors décharge.
        let sessions = candidates.map(\.session).sorted { Self.isEarlier($1, $0) }
        guard let latest = sessions.first(where: { !Self.isDeloaded($0) }) else { return [] }
        return candidates.filter { $0.session === latest }.map { $0.set.toDomain() }.sorted { $0.order < $1.order }
    }

    /// Les `limit` dernières séances terminées ou abandonnées contenant l'exercice hors échauffement et commencées avant `date`,
    /// de la plus récente à la plus ancienne, décharges comprises. Lit les séries de l'exercice, comme `lastSets`, et la note de
    /// l'exercice sur la colonne des notes de chaque séance retenue.
    public func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) throws
        -> [RecentExerciseSession] {
        let contentID = exercise.contentID
        let userID = exercise.userID
        let inProgress = SessionStatus.inProgress.rawValue
        let warmup = SetType.warmup.rawValue
        let descriptor = FetchDescriptor<StoredWorkoutSet>(predicate: #Predicate {
            $0.deletedAt == nil && $0.setType != warmup && $0.contentExerciseID == contentID && $0.userExerciseID == userID
                && $0.session != nil && $0.session?.deletedAt == nil && $0.session?.status != inProgress
        })
        var setsBySession: [ObjectIdentifier: (session: StoredWorkoutSession, sets: [StoredWorkoutSet])] = [:]
        for stored in try modelContext.fetch(descriptor) {
            guard let session = stored.session, session.startedAt < date else { continue }
            setsBySession[ObjectIdentifier(session), default: (session, [])].sets.append(stored)
        }
        let latest = setsBySession.values.sorted { Self.isEarlier($1.session, $0.session) }.prefix(max(0, limit))
        return latest.map { entry in
            let notes = CodableColumn.decode([ExerciseNote].self, from: entry.session.exerciseNotes, default: [])
            return RecentExerciseSession(startedAt: entry.session.startedAt, isDeloaded: Self.isDeloaded(entry.session),
                                         sets: entry.sets.map { $0.toDomain() }.sorted { $0.order < $1.order },
                                         note: ExerciseNote.merged(notes, for: exercise))
        }
    }

    /// Vrai pour une séance faite en décharge appliquée, lue sur la colonne des ajustements sans charger la séance.
    private static func isDeloaded(_ session: StoredWorkoutSession) -> Bool {
        WorkoutSession.isDeloaded(
            applied: CodableColumn.decodeList(SessionAdjustment.self, from: session.appliedAdjustments))
    }

    private static func isEarlier(_ lhs: StoredWorkoutSession, _ rhs: StoredWorkoutSession) -> Bool {
        (lhs.startedAt, lhs.createdAt) < (rhs.startedAt, rhs.createdAt)
    }
}

extension StoredWorkoutSession {
    /// L'en-tête de la séance : les mêmes colonnes que `toDomain()`, sans lire la relation `sets`. Un test compare les deux.
    func toHeader() -> WorkoutSession {
        WorkoutSession(id: id, startedAt: startedAt, endedAt: endedAt, kind: .stored(kind, default: .strength),
                       source: .stored(source, default: .pulse), status: .stored(status, default: .inProgress),
                       programID: programID, routineDayID: routineDayID, title: title,
                       appliedAdjustments: CodableColumn.decodeList(SessionAdjustment.self, from: appliedAdjustments),
                       refusedAdjustments: CodableColumn.decodeList(SessionAdjustment.self, from: refusedAdjustments),
                       overallRPE: overallRPE, note: note, tonnageKg: tonnageKg, durationMinutes: durationMinutes,
                       distanceMeters: distanceMeters, averageHeartRate: averageHeartRate, estimatedRPE: estimatedRPE,
                       healthKitUUID: healthKitUUID,
                       exerciseNotes: CodableColumn.decode([ExerciseNote].self, from: exerciseNotes, default: []),
                       sets: [], createdAt: createdAt, updatedAt: updatedAt)
    }
}
