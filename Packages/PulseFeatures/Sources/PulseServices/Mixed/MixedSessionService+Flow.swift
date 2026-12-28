import Foundation
import PulseDomain

/// The mixed day in progress in this process: the draft (source of truth, written for resuming) and the markers of the rates.
struct ActiveMixed {
    var draft: MixedDraft
    /// True if a HealthKit workout is running: Health denial or a failed start leave it out.
    var recordsHealth: Bool
    var lastDraftWrite: Date
    var lastActivityUpdate: Date
    /// The wall date of the last « Étape suivante », while « Annuler » may still take it back; `nil` otherwise.
    var lastAdvanceAt: Date?
    /// The wall date of the tap that ended the last step: the clock stopped there and the session is saved, ending at that
    /// date, once « Annuler » expires (or at once on « Terminer » or when the screen is left). `nil` while a step is under way.
    var finishedAt: Date?
    /// Advances at each change (step, undo, pause, resume): effects computed before no longer apply.
    var generation = 0

    init(draft: MixedDraft, recordsHealth: Bool, at date: Date) {
        self.draft = draft
        self.recordsHealth = recordsHealth
        lastDraftWrite = date
        lastActivityUpdate = date
    }

    var sessionID: UUID { draft.sessionID }

    var isPaused: Bool { draft.pauses.last.map { $0.end == nil } ?? false }

    /// Every step is done: the session waits out the « Annuler » window before it is saved.
    var isFinishing: Bool { finishedAt != nil }

    func canUndo(at date: Date) -> Bool {
        guard let lastAdvanceAt else { return false }
        return date.timeIntervalSince(lastAdvanceAt) < MixedSessionService.undoWindow
    }

    /// The draft is written now: it is dated and the rate marker goes back to `date`.
    mutating func markDraftWritten(at date: Date) {
        draft.updatedAt = date
        lastDraftWrite = date
    }
}

/// What a change of the mixed day must do outside the actor.
struct MixedEffects {
    /// The generation of the session when the effects were computed.
    var generation: Int
    var texts: [String] = []
    var savesDraft = false
    var updatesActivity = false
}

extension MixedSessionService {
    // MARK: Flows

    /// Starts the keep-alive task and drains the heart rate of the HealthKit workout, if any.
    func consume(heartRates: AsyncStream<Double>?) {
        if let heartRates {
            heartRateTask = Task {
                for await _ in heartRates {}
            }
        }
        keepAliveTask?.cancel()
        let ticks = keepAliveTicks(Self.tickInterval)
        keepAliveTask = Task { [weak self] in
            for await _ in ticks { await self?.handleTick() }
        }
    }

    func stopConsuming() {
        keepAliveTask?.cancel()
        keepAliveTask = nil
        heartRateTask?.cancel()
        heartRateTask = nil
    }

    /// The keep-alive tick. « Annuler » expires on time, pause or not, and the screen is told. While running, the draft is
    /// rewritten every `draftInterval` and the Live Activity updated every `activityInterval`: its stale date slides while
    /// the session goes on.
    func handleTick() async {
        defer {
            handledTickCount += 1
            resumeTickWaiters()
        }
        guard var session = active, !isTransitioning else { return }
        let date = now()
        if let finishedAt = session.finishedAt, !session.canUndo(at: date) {
            // « Annuler » expired after the last step: the session is saved, ending at the tap.
            active = nil
            await finish(session, at: finishedAt)
            return
        }
        var undoExpired = false
        if session.lastAdvanceAt != nil, !session.canUndo(at: date) {
            session.lastAdvanceAt = nil
            undoExpired = true
        }
        var effects = MixedEffects(generation: session.generation)
        if !session.isPaused {
            if date.timeIntervalSince(session.lastDraftWrite) >= Self.draftInterval {
                session.markDraftWritten(at: date)
                effects.savesDraft = true
            }
            if date.timeIntervalSince(session.lastActivityUpdate) >= Self.activityInterval {
                session.lastActivityUpdate = date
                effects.updatesActivity = true
            }
        }
        guard effects.savesDraft || effects.updatesActivity || undoExpired else { return }
        active = session
        await apply(effects, for: session.sessionID)
        if undoExpired { publish() }
    }

    /// The effects of a change, played only if the session is still the one in progress: a finish during the wait must not
    /// see a draft rewritten afterwards. The most recent draft is written; the Live Activity is built at the time of sending,
    /// unless another change happened during the wait and sent its own.
    func apply(_ effects: MixedEffects, for sessionID: UUID) async {
        if effects.savesDraft, let draft = active?.draft, draft.sessionID == sessionID { try? await drafts.save(draft) }
        if effects.updatesActivity, let session = active, session.sessionID == sessionID, session.generation == effects.generation {
            await activity.update(activityState(of: session, at: now()))
        }
        for text in effects.texts where active?.sessionID == sessionID {
            await announcer.announce(text)
        }
    }

    // MARK: States

    func publish() {
        guard let snapshot = current() else { return }
        snapshotContinuation?.yield(snapshot)
    }

    func endSnapshots() {
        snapshotContinuation?.finish()
        snapshotContinuation = nil
    }

    func snapshot(of session: ActiveMixed, at date: Date) -> MixedSnapshot {
        MixedSnapshot(draft: session.draft, progress: MixedTimeline.progress(of: session.draft, at: date),
                      canUndo: session.canUndo(at: date))
    }

    /// While running, the system timers start at `date − time`; during a pause, the times are frozen and nothing goes stale.
    /// Staleness slides by `activityStaleAfter` with a HealthKit workout, which keeps the app awake; without it, the app can be
    /// suspended while the session goes on, so it is pushed back to `unrecordedActivityStaleAfter`.
    /// Once every step is done, the last step shows with both times stopped and `isFinished`, until the session is saved.
    func activityState(of session: ActiveMixed, at date: Date) -> MixedActivityState {
        let sequence = session.draft.circuit.sequence
        let progress = MixedTimeline.progress(of: session.draft, at: date)
        let index = min(progress.currentIndex ?? sequence.count - 1, sequence.count - 1)
        let step = sequence[index].step
        let next = sequence.indices.contains(index + 1) ? sequence[index + 1].step : nil
        let stopped = session.isPaused || session.isFinishing
        let stepSeconds = session.isFinishing ? progress.splits.last?.seconds ?? 0 : progress.currentStepSeconds
        let staleAfter: TimeInterval? = session.isPaused ? nil
            : session.recordsHealth ? Self.activityStaleAfter : Self.unrecordedActivityStaleAfter
        return MixedActivityState(
            sessionID: session.sessionID, title: session.draft.title, stepTitle: stepName(step.exerciseID),
            stepDetail: MixedText.detail(step), stepNumber: index + 1, stepCount: sequence.count,
            nextTitle: next.map { stepName($0.exerciseID) },
            totalTimerStart: stopped ? nil : date.addingTimeInterval(-progress.totalSeconds),
            stepTimerStart: stopped ? nil : date.addingTimeInterval(-stepSeconds),
            frozenTotalSeconds: Int(progress.totalSeconds), frozenStepSeconds: Int(stepSeconds),
            isPaused: session.isPaused, isFinished: session.isFinishing,
            staleDate: staleAfter.map { date.addingTimeInterval($0) })
    }

    // MARK: Tests

    /// Waits until `ticks` ticks have been handled since the service was created.
    func waitUntilHandled(ticks: Int) async {
        guard handledTickCount < ticks else { return }
        await withCheckedContinuation { continuation in
            tickWaiters.append((ticks, continuation))
        }
    }

    private func resumeTickWaiters() {
        let ready = tickWaiters.filter { $0.count <= handledTickCount }
        tickWaiters.removeAll { $0.count <= handledTickCount }
        ready.forEach { $0.continuation.resume() }
    }
}
