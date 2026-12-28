import Foundation
import PulseDomain
import SwiftData

@ModelActor
public actor SwiftDataWorkoutRepository: WorkoutRepository {
    /// Merges the Pulse sessions (synced store) and the sessions imported from Apple Health (local store).
    /// Pulse runs get their heart rate and estimated RPE back from the local summary.
    public func sessions(from: Date, to: Date) throws -> [WorkoutSession] {
        try read(from: from, to: to) { $0.toDomain() }
    }

    /// The same sessions without their sets: the `sets` relationship is never touched, no set is loaded (#214).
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

    /// Starts from the sets of these exercises, then their sessions: no other session is loaded (#214). Sessions imported from
    /// Apple Health have no sets. The date stays out of the predicate, as in `lastSets`.
    public func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) throws -> [WorkoutSession] {
        // A set whose exercise columns are unreadable reads as `.content(id: "")`: no column finds it again.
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

    /// A count query on the synced store, where all Pulse sessions live.
    public func completedPulseSessionCount(kind: SessionKind) throws -> Int {
        let completed = SessionStatus.completed.rawValue
        let pulse = SessionSource.pulse.rawValue
        let kindValue = kind.rawValue
        return try modelContext.fetchCount(FetchDescriptor<StoredWorkoutSession>(predicate: #Predicate {
            $0.deletedAt == nil && $0.status == completed && $0.source == pulse && $0.kind == kindValue
        }))
    }

    /// A single row read, the oldest of the synced store: sessions imported from Apple Health live in the local store and do
    /// not count.
    public func oldestRecordedStart() throws -> Date? {
        let health = SessionSource.appleHealth.rawValue
        var descriptor = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.deletedAt == nil && $0.source != health }, sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.startedAt
    }

    /// At most two rows read: the oldest before `date`, or the next one when the oldest is `excluded`.
    public func oldestRecordedStart(before date: Date, excluding excluded: UUID?) throws -> Date? {
        let health = SessionSource.appleHealth.rawValue
        var descriptor = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.deletedAt == nil && $0.source != health && $0.startedAt < date },
            sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = 2
        return try modelContext.fetch(descriptor).first { $0.id != excluded }?.startedAt
    }

    /// A session imported from Apple Health (`source == .appleHealth`) goes to the local store, the others to the synced store.
    /// If the same session exists in the other store (source change), it is deleted there in the same `save()`.
    /// A Pulse run writes its heart rate and estimated RPE to the local summary and `nil` to the synced store (M8 boundary).
    public func save(_ session: WorkoutSession) throws {
        var stamped = try RunHealthSummaryJoin.store(session, in: modelContext)
        stamped.updatedAt = Date()
        let id = session.id
        if session.source == .appleHealth {
            if let other = try modelContext.first(StoredWorkoutSession.self, where: #Predicate { $0.id == id }) {
                modelContext.delete(other)
                // Its sets leave without leaving a row: their records leave with them, instead of being waited for (#275).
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

    /// Deleted sets keep their row (soft delete): only a set that never arrived has none. A set that arrived before its session
    /// is not yet attached to it.
    public func missingSets(among ids: Set<UUID>) throws -> Set<UUID> {
        guard !ids.isEmpty else { return [] }
        let wanted = Array(ids)
        let present = try modelContext.fetch(FetchDescriptor<StoredWorkoutSet>(predicate: #Predicate { wanted.contains($0.id) }))
            .filter { $0.session != nil }.map(\.id)
        return ids.subtracting(present)
    }

    /// A Pulse session takes its local cardio summary, its track and its photos with it (soft delete, like the session).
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

    /// Non-warm-up sets of the last finished or abandoned session containing the exercise and started before `date`, in order.
    /// A session that only contains warm-ups of the exercise is ignored, and so is a session done with an applied deload: its
    /// lowered loads are not a reference.
    /// Reads the exercise's sets (not each session): only the sets to keep become domain values.
    public func lastSets(for exercise: ExerciseReference, startedBefore date: Date) throws -> [WorkoutSet] {
        let contentID = exercise.contentID
        let userID = exercise.userID
        let inProgress = SessionStatus.inProgress.rawValue
        let warmup = SetType.warmup.rawValue
        let descriptor = FetchDescriptor<StoredWorkoutSet>(predicate: #Predicate {
            $0.deletedAt == nil && $0.setType != warmup && $0.contentExerciseID == contentID && $0.userExerciseID == userID
                && $0.session != nil && $0.session?.deletedAt == nil && $0.session?.status != inProgress
        })
        let mixedDays = try mixedRoutineDayIDs()
        // The date stays out of the predicate, which would compare it to an optional relationship: the sets are already one exercise's.
        let candidates = try modelContext.fetch(descriptor).compactMap { stored in
            stored.session.flatMap { $0.startedAt < date && !Self.isMixed($0, in: mixedDays) ? (session: $0, set: stored) : nil }
        }
        // From the most recent to the oldest: the adjustments are only decoded up to the first non-deload session.
        let sessions = candidates.map(\.session).sorted { Self.isEarlier($1, $0) }
        guard let latest = sessions.first(where: { !Self.isDeloaded($0) }) else { return [] }
        return candidates.filter { $0.session === latest }.map { $0.set.toDomain() }.sorted { $0.order < $1.order }
    }

    /// The last `limit` finished or abandoned sessions containing the exercise outside warm-up and started before `date`, from
    /// the most recent to the oldest, deloads included. Reads the exercise's sets, like `lastSets`, and the exercise's note on
    /// the notes column of each session kept.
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
        let mixedDays = try mixedRoutineDayIDs()
        var setsBySession: [ObjectIdentifier: (session: StoredWorkoutSession, sets: [StoredWorkoutSet])] = [:]
        for stored in try modelContext.fetch(descriptor) {
            guard let session = stored.session, session.startedAt < date, !Self.isMixed(session, in: mixedDays) else { continue }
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

    /// The ids of every routine day with a mixed circuit, soft-deleted days included: the sessions of a deleted program stay
    /// excluded from the per-exercise history. Only the days with a circuit are fetched.
    func mixedRoutineDayIDs() throws -> Set<UUID> {
        Set(try modelContext.fetch(FetchDescriptor<StoredRoutineDay>(predicate: #Predicate { $0.mixedCircuit != nil })).map(\.id))
    }

    /// A mixed session (wall balls ×100, a timed SkiErg) is no reference for the ordinary strength session.
    private static func isMixed(_ session: StoredWorkoutSession, in mixedDays: Set<UUID>) -> Bool {
        session.routineDayID.map(mixedDays.contains) ?? false
    }

    /// True for a session done with an applied deload, read on the adjustments column without loading the session.
    private static func isDeloaded(_ session: StoredWorkoutSession) -> Bool {
        WorkoutSession.isDeloaded(
            applied: CodableColumn.decodeList(SessionAdjustment.self, from: session.appliedAdjustments))
    }

    private static func isEarlier(_ lhs: StoredWorkoutSession, _ rhs: StoredWorkoutSession) -> Bool {
        (lhs.startedAt, lhs.createdAt) < (rhs.startedAt, rhs.createdAt)
    }
}

extension StoredWorkoutSession {
    /// The session header: the same columns as `toDomain()`, without reading the `sets` relationship. A test compares the two.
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
