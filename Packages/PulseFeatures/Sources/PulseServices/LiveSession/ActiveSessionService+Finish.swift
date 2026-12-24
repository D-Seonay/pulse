import Foundation
import PulseDomain

/// The end of the session (spec M4 §14.6, §16, §17): the recap, saving the `WorkoutSession`, abandoning, the forgotten
/// session and the cleanup after a full erase. Each method fits in a single queue operation and calls only the internal
/// helpers: `current()`, `apply(_:)` or `start(_:)`, which go through the queue, would wait for it forever.
extension ActiveSessionService {
    /// Beyond this gap between the last action and now, the session is considered forgotten.
    public static let forgottenAfter: TimeInterval = 3 * 3_600

    /// For a session left open more than 3 h without action, the proposed end time: the last validated set plus its rest, or
    /// the last action with no validated set. `nil` otherwise, with no readable session, or for a past session, which has its
    /// end.
    public func suggestedEnd() async -> Date? {
        let suggested = try? await queue.run { () async throws -> Date? in
            guard let session = try await self.loadSession(), !session.isPastEntry,
                  self.now().timeIntervalSince(session.lastActionAt) > Self.forgottenAfter else { return nil }
            return session.lastValidatedSetEnd ?? session.lastActionAt
        }
        return suggested ?? nil
    }

    /// The recap of the session if it ended at `endedAt`.
    public func recap(endedAt: Date) async throws -> SessionRecap {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            let draft = session.workoutSession(status: .completed, endedAt: endedAt, overallRPE: nil, note: nil,
                                               savedAt: self.now())
            // A session already written by a `finish` whose follow-up failed does not count twice. A past session is compared with
            // what precedes it: records beaten and acute / chronic ratio of that day. The records and plateaus of an exercise
            // read only the sessions that contain it: only those of the session's exercises are loaded.
            let history = try await self.workouts
                .sessions(containing: Set(draft.sets.map(\.exercise)), from: .distantPast, to: session.historyLimit)
                .filter { $0.id != session.id }
            let directory = ExerciseDirectory(library: self.library,
                                              userExercises: try await self.userExercises.all(includeArchived: true))
            // The load kind of the session in progress comes first: it was read when the exercise was added.
            let loadKinds = Dictionary(session.exercises.map { ($0.exercise, $0.loadKind) }, uniquingKeysWith: { first, _ in first })
            let profile = try? await self.profiles.load()
            let load = try await self.loadHistory(of: session, endedAt: endedAt, profile: profile)
            let goals = Dictionary(session.exercises.compactMap { exercise in exercise.longTermGoal.map { (exercise.exercise, $0) } },
                                   uniquingKeysWith: { first, _ in first })
            return SessionRecap.make(draft: draft, history: history, directory: directory,
                                     loadKind: { loadKinds[$0] ?? directory.loadKind(of: $0) }, load: load, profile: profile,
                                     longTermGoals: goals)
        }
    }

    /// Saves the finished session with only its validated sets, recomputes the records, erases the snapshot, ends the
    /// Live Activity and cancels the rest notification, then writes the workout to Apple Health if allowed. The
    /// `WorkoutSession` keeps the identifier of the session in progress: if the write fails, the error goes up, the snapshot stays,
    /// and a new call rewrites the same session without duplicates. Apple Health never keeps the session.
    ///
    /// With no validated set, nothing is written, neither in the history nor in Apple Health: `nothingValidated` goes up and the
    /// session stays in progress, to be abandoned (issue #205).
    public func finish(overallRPE: Int, note: String?, endedAt: Date) async throws -> WorkoutSession {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            guard session.hasValidatedSet else { throw ActiveSessionError.nothingValidated }
            let saved = try await self.write(session.workoutSession(status: .completed, endedAt: endedAt,
                                                                     overallRPE: overallRPE, note: note, savedAt: self.now()))
            try await self.clearSession()
            self.analytics.track(.workoutCompleted(past: session.isPastEntry, exercises: Set(saved.sets.map(\.exercise)).count,
                                                   sets: saved.sets.count))
            return await self.health?.export(saved) ?? saved
        }
    }

    /// The number of finished Pulse strength sessions, for the rating prompt (imported sessions do not count);
    /// 0 if the read fails.
    public func completedSessionCount() async -> Int {
        (try? await workouts.completedPulseSessionCount(kind: .strength)) ?? 0
    }

    /// What Pulse can write to Apple Health; `unavailable` without Apple Health.
    public func healthAccess() async -> HealthWriteAccess {
        await health?.access() ?? .unavailable
    }

    /// The system write request, after the recap's explanation screen.
    public func requestHealthAccess() async -> HealthWriteAccess {
        await health?.requestAccess() ?? .unavailable
    }

    /// Saves the abandoned session with its validated sets, without RPE, then does the same cleanup as `finish`. With no
    /// validated set, nothing is saved. An unreadable snapshot is erased the same way: the session returned then has no set.
    /// Abandoning a past session cancels the entry: nothing is saved **(builder's choice)**. When nothing is
    /// saved, the photos taken under the session identifier are erased.
    public func abandon(endedAt: Date) async throws -> WorkoutSession {
        try await queue.run {
            guard let snapshot = try await self.store.load() else { throw ActiveSessionError.noSession }
            guard let session = LiveSession.decode(snapshot.payload) else {
                try await self.store.clear()
                self.forgetRecordHistory()
                await self.activity.endAll(except: nil)
                await self.restNotifier.cancelRestEnd()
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
            try await self.clearSession()
            self.analytics.track(.workoutAbandoned(past: session.isPastEntry))
            return abandoned
        }
    }

    /// After a full erase: erases the snapshot if one remains, ends all the session Live Activities and
    /// cancels the rest notification, without saving anything.
    public func discardAfterErase() async {
        _ = try? await queue.run {
            try? await self.store.clear()
            self.forgetRecordHistory()
            await self.activity.endAll(except: nil)
            await self.restNotifier.cancelRestEnd()
        }
    }

    /// What the recap's acute / chronic ratio reads, without loading the history (#214): the 28-day window sessions and the
    /// history start, read from the repository. Same bounds as the recap: before `historyLimit`, without the session itself.
    private func loadHistory(of session: LiveSession, endedAt: Date, profile: UserProfile?) async throws -> LoadHistory {
        let recent = try await workouts
            .sessions(from: LoadHistory.windowStart(endedAt: endedAt, calendar: calendar), to: session.historyLimit)
            .filter { $0.id != session.id }
        let oldest = try await workouts.oldestRecordedStart(before: session.historyLimit, excluding: session.id)
        return LoadHistory(recent: recent, calendar: calendar,
                           historyStart: TrainingLoad.historyStart(oldestRecorded: oldest,
                                                                   onboardingCompletedAt: profile?.onboardingCompletedAt))
    }

    /// Writes the session, then recomputes the records of its exercises. Returns the session read back, with its record marks.
    private func write(_ session: WorkoutSession) async throws -> WorkoutSession {
        // A version already written by a `finish` whose follow-up failed may have carried other exercises: they are redone too.
        let replaced = (try? await workouts.session(id: session.id))?.sets.map(\.exercise) ?? []
        try await workouts.save(session)
        // A failed recompute does not hold the session back: the next recompute (import, deletion, session) will set the marks.
        _ = try? await records.recompute(exercises: Set(session.sets.map(\.exercise) + replaced))
        return (try? await workouts.session(id: session.id)) ?? session
    }

    /// Erases the photos of a session that is not saved. A failure is ignored: without a session, these photos are
    /// orphans that nobody reads, and it must not prevent abandoning.
    private func discardPhotos(of sessionID: UUID) async {
        try? await sessionPhotos?.deleteAll(sessionID: sessionID)
    }

    /// Erases the snapshot, ends the Live Activity and cancels the rest notification. The past sessions service has
    /// none: its silent fakes ignore these calls.
    private func clearSession() async throws {
        try await store.clear()
        forgetRecordHistory()
        await activity.end()
        await restNotifier.cancelRestEnd()
    }
}

extension LiveSession {
    /// The end of the rest of the set validated last: 60 s for a warm-up, the rest of its exercise otherwise.
    var lastValidatedSetEnd: Date? {
        let validated = exercises.flatMap { exercise in
            exercise.sets.compactMap { set in set.completedAt.map { (completedAt: $0, set: set, exercise: exercise) } }
        }
        guard let last = validated.max(by: { $0.completedAt < $1.completedAt }) else { return nil }
        return last.completedAt.addingTimeInterval(last.set.setType == .warmup
            ? ActiveSessionService.warmUpRestSeconds : TimeInterval(last.exercise.restSeconds))
    }

    /// The session as it is saved: validated sets only, numbered from 0 to n − 1 in the session's order,
    /// with the target frozen at launch as planned (nothing on the first run, on an added set or on a warm-up)
    /// and the entry as actual; duration rounded to the minute. The sets of a past session, validated at the time of
    /// entry, get times spread over the session, in the order they were validated.
    func workoutSession(status: SessionStatus, endedAt: Date, overallRPE: Int?, note: String?, savedAt: Date) -> WorkoutSession {
        let completedAt = isPastEntry ? spreadCompletions(until: endedAt) : [:]
        var sets: [WorkoutSet] = []
        for exercise in exercises {
            for set in exercise.sets where set.completedAt != nil {
                sets.append(WorkoutSet(
                    id: set.id, order: sets.count, exercise: exercise.exercise, exerciseName: exercise.name, setType: set.setType,
                    supersetGroup: exercise.supersetGroup, plannedWeightKg: set.goal?.weightKg, plannedReps: set.goal?.reps,
                    actualWeightKg: set.weightKg, actualReps: set.reps, durationSeconds: set.durationSeconds,
                    distanceMeters: set.distanceMeters, rpe: set.rpe,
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

    /// The times of the validated sets, spread at equal intervals between the start and `endedAt`: the last one ends the session.
    func spreadCompletions(until endedAt: Date) -> [UUID: Date] {
        let validated = exercises.flatMap(\.sets).compactMap { set in set.completedAt.map { (id: set.id, at: $0) } }
            .sorted { $0.at < $1.at }
        let step = max(0, endedAt.timeIntervalSince(startedAt)) / Double(max(1, validated.count))
        return Dictionary(validated.enumerated().map { index, set in
            (set.id, startedAt.addingTimeInterval(step * Double(index + 1)))
        }, uniquingKeysWith: { first, _ in first })
    }
}
