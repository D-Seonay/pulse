import Foundation
import PulseDomain

/// The flows of the run in progress (points, heart rate, keep-alive ticks) and the effects they trigger outside the actor.
extension RunSessionService {
    // MARK: Flows

    func consume(points: AsyncStream<RunLocationEvent>?, heartRates: AsyncStream<Double>?) {
        if let points { consume(points, for: run?.sessionID) }
        if let heartRates {
            heartRateTask = Task { [weak self] in
                for await bpm in heartRates { await self?.handle(heartRate: bpm) }
            }
        }
        // With no point or heart rate (location denied, no signal), the draft stays dated as time passes: an
        // interrupted run thus keeps its duration.
        keepAliveInterval = nil
        refreshKeepAlive()
    }

    /// Follows the location flow of run `sessionID`, at the start as after a restart.
    func consume(_ points: AsyncStream<RunLocationEvent>, for sessionID: UUID?) {
        pointTask = Task { [weak self] in
            for await event in points { await self?.handle(event) }
            // A requested stop (finish, abandon) cancels the task before closing the flow; otherwise, it is the system.
            if !Task.isCancelled { await self?.handlePointsEnded(for: sessionID) }
        }
    }

    /// One tick per second while a guided intervals workout is not finished, to change block on time; every 10 s otherwise.
    /// The keep-alive task only restarts if the cadence changes.
    func refreshKeepAlive() {
        guard let active = run else { return }
        let interval = active.isRunningIntervals ? Self.intervalTick : Self.draftInterval
        guard interval != keepAliveInterval else { return }
        keepAliveTask?.cancel()
        keepAliveInterval = interval
        let ticks = keepAliveTicks(interval)
        keepAliveTask = Task { [weak self] in
            for await _ in ticks { await self?.handleTick() }
        }
    }

    func stopConsuming() {
        pointTask?.cancel()
        pointTask = nil
        heartRateTask?.cancel()
        heartRateTask = nil
        keepAliveTask?.cancel()
        keepAliveTask = nil
        keepAliveInterval = nil
        locationRestartTask?.cancel()
        locationRestartTask = nil
    }

    func handle(_ event: RunLocationEvent) async {
        switch event {
        case .point(let point): await handle(point)
        case .stationary, .unavailable:
            // Counted as processed once the Live Activity is updated.
            defer {
                handledPointCount += 1
                resumeWaiters()
            }
            if let effects = handleLocationState(event), let sessionID = run?.sessionID { await apply(effects, for: sessionID) }
        }
    }

    /// A state with no point. « Immobile » suspends the silence count until the next point, and entering this state updates
    /// the Live Activity, with its stale date pushed back, before the system suspends the app (#291). « Indisponible » is a
    /// signal loss reported by the system: the state goes back to searching right away.
    private func handleLocationState(_ event: RunLocationEvent) -> RunEffects? {
        guard var active = run else { return nil }
        let becomesStationary = event == .stationary && !active.isStationary
        active.isStationary = event == .stationary
        let lostSignal = event == .unavailable && active.gps != .searching
        if lostSignal {
            active.gps = .searching
            logger.notice("Course : position indisponible, retour en recherche du signal")
        }
        var effects: RunEffects?
        if becomesStationary, !active.isPaused {
            active.lastActivityUpdate = now()
            effects = RunEffects(generation: active.generation, updatesActivity: true)
        }
        run = active
        if lostSignal { publish() }
        return effects
    }

    func handle(_ point: RunTrackPoint) async {
        defer {
            handledPointCount += 1
            resumeWaiters()
        }
        // The run leaves `run` for the computations: the points array is not copied at each point.
        guard var active = run else { return }
        run = nil
        let date = now()
        active.draft.points.append(point)
        active.gps = RunGPSQuality(accuracy: point.horizontalAccuracy)
        active.hadFix = true
        active.lastSignalAt = date
        active.isStationary = false
        active.locationRestarts = 0
        active.positionUnavailable = false
        let wasWatching = active.watchesForgetting
        let kilometer = active.builder.add(point, isPaused: active.isPaused)
        active.refreshSamples()
        var effects = RunEffects(generation: active.generation)
        if !active.isPaused {
            // The block change comes before the km: it says what to do now.
            let blocks = active.intervalEvents(at: date)
            var events = blocks + active.announcementEvents(kilometer: kilometer, at: point.timestamp)
            // An off-target pace is only said when there is nothing else to say, and only with voice announcements.
            if events.isEmpty, preferences.announcesKilometres { events = active.paceEvents(at: date) }
            if preferences.announcesKilometres { effects.texts = events.map(spokenText) }
            if !blocks.isEmpty { effects.updatesActivity = true }
            let reference = active.movementReference
            // The first point kept opens the forgotten-run watch; after that, each movement new enough pushes it back.
            if active.watchesForgetting,
               !wasWatching || reference.timeIntervalSince(active.reminderReference) > Self.reminderStep {
                active.reminderReference = reference
                effects.reminder = .schedule(reference.addingTimeInterval(Self.forgottenAfter))
            }
        }
        if date.timeIntervalSince(active.lastDraftWrite) >= Self.draftInterval {
            active.markDraftWritten(at: date)
            effects.savesDraft = true
        }
        if effects.updatesActivity || kilometer != nil || date.timeIntervalSince(active.lastActivityUpdate) >= Self.activityInterval {
            active.lastActivityUpdate = date
            effects.updatesActivity = true
        }
        run = active
        refreshKeepAlive()
        await apply(effects, for: active.sessionID)
        publish()
    }

    func handle(heartRate bpm: Double) async {
        defer {
            handledHeartRateCount += 1
            resumeWaiters()
        }
        guard var active = run else { return }
        run = nil
        active.heartRate = bpm
        active.draft.heartRates.append(bpm)
        let date = now()
        let savesDraft = date.timeIntervalSince(active.lastDraftWrite) >= Self.draftInterval
        if savesDraft { active.markDraftWritten(at: date) }
        run = active
        await apply(RunEffects(generation: active.generation, savesDraft: savesDraft), for: active.sessionID)
        publish()
    }

    /// The location flow ended with no stop requested (location turned off in settings, system error):
    /// it is logged, the run still in progress goes back to searching for the signal, and tracking is restarted after a
    /// wait (`locationRestartDelays`). Once the restarts are used up, the run continues on time and the screen says so,
    /// without promising the distance will come back. A point received resets the restart count to zero.
    func handlePointsEnded(for sessionID: UUID?) {
        guard var active = run, active.sessionID == sessionID else { return }
        logger.error("Course : flux de localisation terminé avant la fin de la course")
        active.isStationary = false
        active.gps = .searching
        let attempt = active.locationRestarts
        let delay = attempt < Self.locationRestartDelays.count ? Self.locationRestartDelays[attempt] : nil
        active.locationRestarts += 1
        if delay == nil {
            active.positionUnavailable = true
            logger.error("Course : localisation non relancée, la course continue au temps")
        }
        run = active
        publish()
        guard let delay else { return }
        locationRestartTask = Task { [weak self] in
            guard let self else { return }
            await self.restartDelay(delay)
            if !Task.isCancelled { await self.restartLocation(for: sessionID) }
        }
    }

    /// Restarts tracking of run `sessionID` if it is still in progress. A run finished during startup has
    /// already stopped location before it: it is stopped again, unless another run took it.
    private func restartLocation(for sessionID: UUID?) async {
        guard isCurrentRun(sessionID) else { return }
        let points = await location.start(keepsRunningInBackground: true)
        guard isCurrentRun(sessionID), !Task.isCancelled else {
            if run == nil, !isTransitioning { await location.stop() }
            return
        }
        consume(points, for: sessionID)
    }

    private func isCurrentRun(_ sessionID: UUID?) -> Bool {
        guard let sessionID else { return false }
        return isCurrent(sessionID)
    }

    /// The keep-alive tick, with no effect while paused. With no point since `signalLostAfter`, and if the system does not say the device
    /// is stationary, the signal goes back to searching and the screen says so. The draft is rewritten if 10 s have passed since the
    /// last write (while paused, it is frozen since the pause), and the Live Activity is updated if 15 s have passed with no
    /// point: its stale date slides while the run goes on, stationary or not. A guided intervals workout that changes block
    /// announces it, updates the Live Activity and the screen.
    func handleTick() async {
        defer {
            handledTickCount += 1
            resumeWaiters()
        }
        guard var active = run, !active.isPaused else { return }
        let date = now()
        let lostSignal = active.dropSignalIfSilent(at: date)
        if lostSignal { logger.notice("Course : plus de point GPS, retour en recherche du signal") }
        var effects = RunEffects(generation: active.generation)
        let events = active.intervalEvents(at: date)
        if !events.isEmpty, preferences.announcesKilometres { effects.texts = events.map(spokenText) }
        if !events.isEmpty || date.timeIntervalSince(active.lastActivityUpdate) >= Self.activityInterval {
            active.lastActivityUpdate = date
            effects.updatesActivity = true
        }
        if date.timeIntervalSince(active.lastDraftWrite) >= Self.draftInterval {
            active.markDraftWritten(at: date)
            effects.savesDraft = true
        }
        guard effects.savesDraft || effects.updatesActivity || lostSignal else { return }
        run = active
        if !events.isEmpty { refreshKeepAlive() }
        await apply(effects, for: active.sessionID)
        if !events.isEmpty || lostSignal { publish() }
    }

    /// The effects of a change, played only if the run is still the one in progress: a finish during the wait must not
    /// see a draft rewritten afterwards. The draft goes first, for resuming after a crash; the most recent one is
    /// written, not the one from before a wait during which other points arrived.
    ///
    /// The Live Activity and the reminder depend on the pause: a pause or a resume finished during the wait played its own
    /// effects, and those computed before it no longer apply. The Live Activity is built at the time of sending.
    func apply(_ effects: RunEffects, for sessionID: UUID) async {
        if effects.savesDraft, let draft = run?.draft, draft.sessionID == sessionID { try? await drafts.save(draft) }
        if effects.updatesActivity, let active = unchanged(sessionID, effects.generation) {
            await activity.update(activityState(of: active, at: now()))
        }
        switch effects.reminder {
        case .schedule(let date)? where unchanged(sessionID, effects.generation) != nil:
            await reminders.scheduleForgotten(at: date)
        case .cancel? where unchanged(sessionID, effects.generation) != nil:
            await reminders.cancelForgotten()
        default: break
        }
        for text in effects.texts where isCurrent(sessionID) {
            await announcer.announce(text)
        }
    }

    func isCurrent(_ sessionID: UUID) -> Bool {
        run?.sessionID == sessionID
    }

    /// The run in progress if it is still the same, with no pause or resume since `generation`.
    func unchanged(_ sessionID: UUID, _ generation: Int) -> ActiveRun? {
        guard let active = run, active.sessionID == sessionID, active.generation == generation else { return nil }
        return active
    }
}
