import Foundation
import PulseDomain

extension RunSessionService {
    // MARK: Fin

    /// Finishes, writes to Health (if allowed), saves session + track, empties the draft. Returns the saved session.
    public func finish() async throws -> RunRecapData {
        try await finish(at: now())
    }

    /// Finishes at the time of the last movement (forgotten run).
    public func finish(at end: Date) async throws -> RunRecapData {
        guard let active = run, !isTransitioning else { throw RunSessionError.noRun }
        run = nil
        stopConsuming()
        if !active.draft.locationDenied { await location.stop() }
        var draft = active.draft
        draft.pauses = Self.pauses(draft.pauses, closedAt: end)
        // An end before the last point (forgotten run) replays the run up to it; otherwise the live builder is enough.
        let builder = end < (draft.points.last?.timestamp ?? end)
            ? RunTrackBuilder.replay(startedAt: draft.startedAt, points: draft.points.filter { $0.timestamp <= end }, pauses: draft.pauses)
            : active.builder
        // A failed write to Health does not prevent saving the run in Pulse.
        let entry = Self.healthEntry(draft, builder: builder, end: end)
        var health = RunHealthWrite.none
        if active.recordsHealth { health = await healthWrite { try await self.recorder.finish(entry) } }
        // With no live session to finish (stopped by the system, failed or never started), the workout is written without it.
        // A workout that HealthKit will write on unlock is not written a second time.
        if health == .none, await recorder.writeAccess() == .authorized {
            health = await healthWrite { try await self.recorder.save(entry) }
        }
        if health != .none {
            // Kept before saving the session: if saving fails, the retry reuses this workout. Only
            // the write is carried over to the original draft, whose pauses are not bounded at the end.
            draft.healthWrite = health
            var kept = active.draft
            kept.healthWrite = health
            try? await drafts.save(kept)
        }
        await activity.end()
        await reminders.cancelForgotten()
        let recap = try await persist(draft, builder: builder, end: end, healthKitID: health.workoutID)
        try? await drafts.clear()
        endSnapshots()
        analytics.track(.runCompleted)
        return recap
    }

    /// Saves the draft's run, interrupted with no live HealthKit session: it stops at its last movement.
    /// The workout is written to Health, unless an interrupted finish already did.
    public func saveInterrupted() async throws -> RunRecapData {
        guard !isTransitioning else { throw RunSessionError.noRun }
        let stored: RunDraft
        if let active = run {
            run = nil
            stopConsuming()
            if active.recordsHealth { await recorder.discard() }
            if !active.draft.locationDenied { await location.stop() }
            stored = active.draft
        } else {
            guard let loaded = try await drafts.load(), await !clearIfAlreadySaved(loaded) else { throw RunSessionError.noRun }
            // A HealthKit session attached to the launch, with no run to drive it, is finished before writing the workout.
            await recorder.discard()
            stored = loaded
        }
        let end = Self.interruptedEnd(of: stored).end
        var draft = stored
        draft.pauses = Self.pauses(stored.pauses, closedAt: end)
        let builder = RunTrackBuilder.replay(
            startedAt: draft.startedAt, points: draft.points.filter { $0.timestamp <= end }, pauses: draft.pauses)
        // A finish whose save failed has already written the workout, or left it to HealthKit for the unlock:
        // it is not written a second time.
        if draft.healthWrite == .none, await recorder.writeAccess() == .authorized {
            let entry = Self.healthEntry(draft, builder: builder, end: end)
            draft.healthWrite = await healthWrite { try await self.recorder.save(entry) }
            // Kept before saving the session, as at the finish: a new attempt does not rewrite the workout. Only
            // the write is carried over to the original draft: its unbounded pauses give the new attempt the same end
            // and the same distance as the workout written.
            if draft.healthWrite != .none {
                var kept = stored
                kept.healthWrite = draft.healthWrite
                try? await drafts.save(kept)
            }
        }
        // The interrupted process's Live Activity may still be displayed.
        await activity.endAll()
        await reminders.cancelForgotten()
        let recap = try await persist(draft, builder: builder, end: end, healthKitID: draft.healthWrite.workoutID)
        try? await drafts.clear()
        endSnapshots()
        analytics.track(.runCompleted)
        return recap
    }

    /// Abandons the run in progress, or the draft of an interrupted run: nothing is saved.
    public func discard() async {
        let active = run
        run = nil
        stopConsuming()
        await stopPreview()
        if let active {
            if active.recordsHealth { await recorder.discard() }
            if !active.draft.locationDenied { await location.stop() }
            await activity.end()
        } else {
            await recorder.discard()
            await activity.endAll()
        }
        await reminders.cancelForgotten()
        try? await drafts.clear()
        endSnapshots()
    }

    // MARK: Recap

    /// Writes the recap's RPE and note. `rpe: nil` leaves the session with no RPE noted: the load then takes the estimated RPE.
    public func completeRecap(sessionID: UUID, rpe: Double?, note: String?) async throws {
        guard var session = try await workouts.session(id: sessionID) else { throw RunSessionError.noRun }
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        session.overallRPE = rpe
        session.note = trimmed?.isEmpty == false ? trimmed : nil
        session.updatedAt = now()
        try await workouts.save(session)
    }

    /// Deletes the session, its track, its GPX file and the workout written to Health. A Health failure does not block
    /// the deletion. With no Health identifier (write left to HealthKit, iPhone locked), the workout is looked up by
    /// the run's own identifier.
    public func deleteRun(sessionID: UUID) async throws {
        let session = try await workouts.session(id: sessionID)
        try await tracks.delete(sessionID: sessionID)
        try await workouts.delete(id: sessionID)
        await bestEfforts?.remove([sessionID])
        RunGPXFile.remove(sessionID: sessionID)
        if let healthKitID = session?.healthKitUUID.flatMap(UUID.init(uuidString:)) {
            try? await recorder.deleteWorkout(id: healthKitID)
        } else if session != nil {
            try? await recorder.deleteWorkout(forRun: sessionID)
        }
    }

    // MARK: Internals

    /// Saves the session then the track. The first save already carries the average heart rate and the estimated RPE, which the
    /// repository keeps local (M8 boundary): later saves reuse these stored values.
    private func persist(_ draft: RunDraft, builder: RunTrackBuilder, end: Date, healthKitID: UUID?) async throws -> RunRecapData {
        let date = now()
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: end)
        let averageHeartRate = draft.heartRates.isEmpty ? nil : draft.heartRates.reduce(0, +) / Double(draft.heartRates.count)
        let birthDate = (try? await profiles.load())?.birthDate
        let maxHeartRate = EstimatedRPE.maxHeartRate(birthDate: birthDate, at: draft.startedAt, calendar: calendar)
        let session = WorkoutSession(
            id: draft.sessionID, startedAt: draft.startedAt, endedAt: end, kind: .run, source: .pulse, status: .completed,
            programID: draft.launch.programID, routineDayID: draft.launch.routineDayID, title: draft.launch.title,
            durationMinutes: moving / 60, distanceMeters: draft.locationDenied ? nil : builder.distanceMeters,
            averageHeartRate: averageHeartRate,
            estimatedRPE: EstimatedRPE.rpe(averageHeartRate: averageHeartRate, maxHeartRate: maxHeartRate),
            healthKitUUID: healthKitID?.uuidString, createdAt: date, updatedAt: date)
        try await workouts.save(session)
        guard !builder.accepted.isEmpty else { return RunRecapData(session: session, track: nil) }
        let samples = builder.segmentSamples(pauses: draft.pauses)
        // The efforts of a guided intervals workout, recomputed up to the end as during the run, for their pace.
        let efforts = draft.launch.intervals.map { workout in
            IntervalTimeline.progress(of: workout, samples: samples, skips: draft.intervalSkips, movingSeconds: moving)
                .efforts(hasDistance: !draft.locationDenied)
        } ?? []
        let track = RunTrack(
            id: draft.sessionID, points: RouteSimplifier.simplify(builder.accepted),
            splits: builder.splits(pauses: draft.pauses, end: end), elevationGainMeters: builder.elevationGainMeters(),
            intervalEfforts: efforts, createdAt: date, updatedAt: date)
        try await tracks.save(track)
        // The best segments come from the raw points in moving time: more accurate than those read back from the simplified track.
        await bestEfforts?.save([RunBestEffortIndex.efforts(sessionID: draft.sessionID, samples: samples)])
        return RunRecapData(session: session, track: track)
    }

    /// The pauses bounded at `end`: an open pause closes there, a pause started later disappears.
    static func pauses(_ pauses: [RunPause], closedAt end: Date) -> [RunPause] {
        pauses.compactMap { pause in
            guard pause.start < end else { return nil }
            return RunPause(start: pause.start, end: min(pause.end ?? end, end))
        }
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

    static func healthEntry(_ draft: RunDraft, builder: RunTrackBuilder, end: Date) -> RunWorkoutEntry {
        RunWorkoutEntry(
            sessionID: draft.sessionID, start: draft.startedAt, end: end, pauses: draft.pauses,
            distanceMeters: draft.locationDenied ? nil : builder.distanceMeters, route: builder.accepted)
    }
}

/// What writing the run to Health produced.
enum RunHealthWrite: Equatable {
    /// Nothing written: no access, no live session or a failure.
    case none
    case written(UUID)
    /// HealthKit will write it when the iPhone unlocks, with no identifier known for now.
    case deferred

    var workoutID: UUID? {
        if case .written(let id) = self { id } else { nil }
    }
}

extension RunDraft {
    /// The Health write already done for this run, kept in the draft so it is never done again.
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
