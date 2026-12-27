import Foundation
import PulseDomain

extension MixedSessionService {
    // MARK: Stop

    /// « Arrêter »: `saving` keeps the completed steps as a session, like a finish; otherwise nothing is saved and the
    /// HealthKit workout is dropped. With no completed step, there is nothing to save: the session is dropped either way.
    /// After the last step, the session ends at that tap, where the clock stopped.
    public func stop(saving: Bool) async {
        guard let session = active, !isTransitioning else { return }
        active = nil
        guard saving, !session.draft.stepEnds.isEmpty else {
            await drop(session)
            return
        }
        await finish(session, at: session.finishedAt ?? now())
    }

    /// Writes the workout to Health (if allowed), saves the session with its completed steps and clears the draft. A failed
    /// Health write does not prevent saving the session. `session` is no longer the one in progress; the recovery waits.
    func finish(_ session: ActiveMixed, at end: Date) async {
        isTransitioning = true
        defer { isTransitioning = false }
        stopConsuming()
        var draft = session.draft
        draft.pauses = RunSessionService.pauses(draft.pauses, closedAt: end)
        let entry = healthEntry(draft, end: end)
        var health = RunHealthWrite.none
        if session.recordsHealth { health = await healthWrite { try await self.recorder.finish(entry) } }
        // With no live session to finish (stopped by the system, failed or never started), the workout is written without it.
        if health == .none, await recorder.writeAccess() == .authorized {
            health = await healthWrite { try await self.recorder.save(entry) }
        }
        // Kept before saving the session: if saving fails, the recovery saves the same steps and reuses this workout. Only the
        // Health write and the end are carried over to the stored draft, whose pauses are not bounded at the end.
        var kept = session.draft
        kept.healthWrite = health
        kept.updatedAt = end
        try? await drafts.save(kept)
        draft.healthWrite = health
        await activity.end()
        await persist(draft, end: end)
    }

    /// Drops `session`, no longer the one in progress: nothing is saved. The recovery waits.
    func drop(_ session: ActiveMixed) async {
        isTransitioning = true
        defer { isTransitioning = false }
        stopConsuming()
        if session.recordsHealth { await recorder.discard() }
        await activity.end()
        try? await drafts.clear()
        endSnapshots()
    }

    // MARK: Recap

    /// Writes the recap's RPE and note. `rpe: nil` leaves the session with no RPE noted. The recap is no longer owed, unless
    /// the write failed: it is offered again.
    public func completeRecap(sessionID: UUID, rpe: Double?, note: String?) async {
        do {
            guard var session = try await workouts.session(id: sessionID) else {
                clearPendingRecap(sessionID)
                return
            }
            let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
            session.overallRPE = rpe
            session.note = trimmed?.isEmpty == false ? trimmed : nil
            session.updatedAt = now()
            try await workouts.save(session)
            clearPendingRecap(sessionID)
        } catch {
            logger.failure("Mixed recap not saved", error)
        }
    }

    /// The recap of the saved session `sessionID` against the previous completed session of the same day; `nil` if the session
    /// is not found.
    public func recap(sessionID: UUID, circuit: MixedCircuit) async -> MixedRecap? {
        guard let session = try? await workouts.session(id: sessionID) else { return nil }
        var previous: WorkoutSession?
        if let routineDayID = session.routineDayID {
            previous = await previousSession(routineDayID: routineDayID, before: session.startedAt, excluding: sessionID) {
                MixedSessionShape.matches($0, circuit: circuit)
            }
        }
        return MixedRecap.make(session: session, circuit: circuit, previous: previous)
    }

    /// The saved session whose recap is still owed (a finish from the Live Activity, then the process died), its recap built
    /// from its sets alone; `nil` when none. A session that no longer exists is no longer owed.
    public func pendingRecap() async -> MixedSessionRecap? {
        guard let sessionID = pendingRecaps.load() else { return nil }
        let session: WorkoutSession?
        do {
            session = try await workouts.session(id: sessionID)
        } catch {
            logger.failure("Pending mixed recap not read", error)
            return nil
        }
        guard let session else {
            clearPendingRecap(sessionID)
            return nil
        }
        var previous: WorkoutSession?
        if let routineDayID = session.routineDayID {
            // Without the circuit, the reference is the last session of the day that looks saved by the mixed flow.
            previous = await previousSession(routineDayID: routineDayID, before: session.startedAt, excluding: sessionID,
                                             where: MixedSessionShape.looksMixed)
        }
        return MixedSessionRecap(session: session, recap: MixedRecap.make(session: session, previous: previous))
    }

    private func clearPendingRecap(_ sessionID: UUID) {
        if pendingRecaps.load() == sessionID { pendingRecaps.save(nil) }
    }

    /// For each step of `circuit` (index in `circuit.steps`), the load of the last completed session of the day: the first
    /// loaded set found for that step, read by its order in the sequence. A set done with another exercise is left out.
    public func lastLoads(routineDayID: UUID, circuit: MixedCircuit) async -> [Int: Double] {
        guard let previous = await previousSession(routineDayID: routineDayID, before: now(), excluding: nil, where: {
            MixedSessionShape.matches($0, circuit: circuit)
        }) else { return [:] }
        let sequence = circuit.sequence
        var loads: [Int: Double] = [:]
        for set in previous.sets.sorted(by: { $0.order < $1.order }) {
            guard let load = set.actualWeightKg, sequence.indices.contains(set.order) else { continue }
            let position = sequence[set.order]
            guard set.exercise == .content(id: position.step.exerciseID), loads[position.index] == nil else { continue }
            loads[position.index] = load
        }
        return loads
    }

    // MARK: Internals

    /// The most recent completed session of the day started before `date` that `isReference` accepts, with its sets: a
    /// strength session logged on the same day (past session, older app version) is skipped, never compared.
    func previousSession(routineDayID: UUID, before date: Date, excluding excluded: UUID?,
                         where isReference: (WorkoutSession) -> Bool) async -> WorkoutSession? {
        do {
            let headers = try await workouts.sessionHeaders(from: .distantPast, to: date).filter {
                $0.routineDayID == routineDayID && $0.status == .completed && $0.id != excluded
            }
            for header in headers.reversed() {
                if let session = try await workouts.session(id: header.id), isReference(session) { return session }
            }
            return nil
        } catch {
            logger.failure("Previous mixed session not read", error)
            return nil
        }
    }

    /// Saves the draft's completed steps as a session ending at `end` (pauses already bounded there), then clears the draft.
    /// If saving fails, the draft stays: the recovery offers it again.
    func persist(_ draft: MixedDraft, end: Date) async {
        defer { endSnapshots() }
        let progress = MixedTimeline.progress(of: draft, at: end)
        do {
            try await workouts.save(session(of: draft, progress: progress, end: end))
        } catch {
            logger.failure("Mixed session not saved", error)
            return
        }
        pendingRecaps.save(draft.sessionID)
        try? await drafts.clear()
        let isDone = progress.currentIndex == nil
        analytics.track(.mixedSessionFinished(isDone ? .completed : .stopped, steps: progress.splits.count))
    }

    /// The session: one working set per completed step, its time rounded to the second. The duration is the whole moving
    /// time, the unfinished step of a stopped session included.
    private func session(of draft: MixedDraft, progress: MixedProgress, end: Date) -> WorkoutSession {
        let date = now()
        let sets = progress.splits.enumerated().map { order, split in
            let step = split.position.step
            var meters: Double?
            var reps: Int?
            switch step.target {
            case .meters(let value): meters = value
            case .reps(let value): reps = value
            case .seconds: break
            }
            return WorkoutSet(
                order: order, exercise: .content(id: step.exerciseID), exerciseName: stepName(step.exerciseID),
                setType: .working, actualWeightKg: step.loadKg, actualReps: reps, durationSeconds: Int(split.seconds.rounded()),
                distanceMeters: meters,
                completedAt: Self.wallDate(atMoving: draft.stepEnds[order], startedAt: draft.startedAt, pauses: draft.pauses))
        }
        return WorkoutSession(
            id: draft.sessionID, startedAt: draft.startedAt, endedAt: end, kind: .strength, source: .pulse, status: .completed,
            programID: draft.programID, routineDayID: draft.routineDayID, title: draft.title,
            durationMinutes: progress.totalSeconds / 60, healthKitUUID: draft.healthKitUUID?.uuidString, sets: sets,
            createdAt: date, updatedAt: date)
    }

    /// The wall date at which the stopwatch showed `moving` seconds, pauses skipped.
    static func wallDate(atMoving moving: Double, startedAt: Date, pauses: [RunPause]) -> Date {
        var date = startedAt
        var remaining = moving
        for pause in pauses.sorted(by: { $0.start < $1.start }) where pause.start >= date {
            let running = pause.start.timeIntervalSince(date)
            guard remaining > running else { break }
            remaining -= running
            guard let end = pause.end else { return pause.start }
            date = end
        }
        return date.addingTimeInterval(remaining)
    }

    /// A write to Health: a failure or the absence of a live session gives nothing, and the fallback can write the workout.
    func healthWrite(_ write: () async throws -> UUID?) async -> RunHealthWrite {
        do {
            return try await write().map(RunHealthWrite.written) ?? .none
        } catch is RunWorkoutWriteDeferred {
            return .deferred
        } catch {
            return .none
        }
    }

    /// The workout: start, end, pauses and the distance of the run steps done (`nil` without one).
    func healthEntry(_ draft: MixedDraft, end: Date) -> RunWorkoutEntry {
        let meters = MixedTimeline.progress(of: draft, at: end).splits.reduce(0.0) { total, split in
            guard split.position.step.isRun, case .meters(let value) = split.position.step.target else { return total }
            return total + value
        }
        return RunWorkoutEntry(sessionID: draft.sessionID, start: draft.startedAt, end: end, pauses: draft.pauses,
                               distanceMeters: meters > 0 ? meters : nil)
    }
}

extension MixedDraft {
    /// The Health write already done for this session, kept in the draft so it is never done again.
    var healthWrite: RunHealthWrite {
        get {
            if let healthKitUUID { return .written(healthKitUUID) }
            return healthWriteDeferred ? .deferred : .none
        }
        set {
            healthKitUUID = newValue.workoutID
            healthWriteDeferred = newValue == .deferred
        }
    }
}
