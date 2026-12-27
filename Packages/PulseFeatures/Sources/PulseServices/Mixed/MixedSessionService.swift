import Foundation
import PulseDomain

public enum MixedSessionError: Error, Equatable {
    /// A mixed day is already in progress, or its draft waits for recovery.
    case alreadyRunning
    /// The circuit has no step.
    case emptyCircuit
}

/// Drives a mixed day (Hyrox style): one continuous stopwatch, « Étape suivante » cutting the steps, the HealthKit workout,
/// voice announcements, the Live Activity, the resume draft and the final save. Modelled on `RunSessionService`.
///
/// The clock is pure (`MixedTimeline`): the draft keeps the start, the pauses and the step ends, and every time is computed
/// from them, never accumulated. The injected clock decides the rates of the draft and the Live Activity.
public actor MixedSessionService {
    /// « Annuler » stays available this long after a step change.
    public static let undoWindow: TimeInterval = 5
    /// The rate of the keep-alive task while a session is in progress.
    public static let tickInterval: TimeInterval = 1
    /// Minimum gap between two writes of the draft as time passes; a step change, a pause or a resume writes it at once.
    public static let draftInterval: TimeInterval = 10
    /// Minimum gap between two Live Activity updates as time passes; a step change, a pause or a resume updates it at once.
    public static let activityInterval: TimeInterval = 15
    /// The Live Activity is stale if nothing has updated it for this long, as for a run.
    public static let activityStaleAfter: TimeInterval = RunSessionService.activityStaleAfter
    /// Without a HealthKit workout, nothing keeps the app awake in the background: the activity is reported interrupted only
    /// after hours without update, as for a run without location.
    public static let unrecordedActivityStaleAfter: TimeInterval = RunSessionService.unlocatedActivityStaleAfter

    let recorder: any RunWorkoutRecording
    let announcer: any RunAnnouncing
    let activity: any MixedActivityControlling
    let drafts: any MixedDraftStore
    let workouts: any WorkoutRepository
    let preferences: any RunPreferencesStore
    /// The saved session whose recap is still owed, kept across launches.
    let pendingRecaps: any MixedRecapPendingStore
    /// The localized name of an exercise, from its content identifier.
    let stepName: @Sendable (String) -> String
    /// Anonymous usage statistics: a mixed day started or saved (docs/analytics.md).
    let analytics: any AnalyticsTracking
    let now: @Sendable () -> Date
    let keepAliveTicks: @Sendable (TimeInterval) -> AsyncStream<Void>

    /// The session in progress in this process.
    var active: ActiveMixed?
    /// True during a start, a reattachment, a finish, a drop or an interrupted save, which other calls do not interrupt: the
    /// recovery never sees the draft of a session being saved or dropped.
    var isTransitioning = false {
        didSet {
            if !isTransitioning { resumeSettleWaiters() }
        }
    }
    /// The callers of `settled()`, resumed when the transition in progress is over.
    var settleWaiters: [CheckedContinuation<Void, Never>] = []
    var keepAliveTask: Task<Void, Never>?
    /// Drains the heart rate of the HealthKit workout, which the mixed day does not use.
    var heartRateTask: Task<Void, Never>?
    var snapshotContinuation: AsyncStream<MixedSnapshot>.Continuation?

    /// Ticks handled since creation, so tests wait for their handling without an arbitrary delay.
    var handledTickCount = 0
    var tickWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    public init(recorder: any RunWorkoutRecording, announcer: any RunAnnouncing, activity: any MixedActivityControlling,
                drafts: any MixedDraftStore, workouts: any WorkoutRepository, preferences: any RunPreferencesStore,
                stepName: @escaping @Sendable (String) -> String, analytics: any AnalyticsTracking = NoAnalytics(),
                pendingRecaps: any MixedRecapPendingStore = UserDefaultsMixedRecapPendingStore(),
                now: @escaping @Sendable () -> Date,
                keepAliveTicks: @escaping @Sendable (TimeInterval) -> AsyncStream<Void> = RunSessionService.periodicTicks(every:)) {
        self.recorder = recorder
        self.announcer = announcer
        self.activity = activity
        self.drafts = drafts
        self.workouts = workouts
        self.preferences = preferences
        self.stepName = stepName
        self.analytics = analytics
        self.pendingRecaps = pendingRecaps
        self.now = now
        self.keepAliveTicks = keepAliveTicks
    }

    // MARK: Running screen

    /// A single subscriber, the running screen: a new call ends the previous stream. The stream returns the current state right
    /// away, then a state at each step change, undo, pause or resume; it ends with the session.
    public func snapshots() -> AsyncStream<MixedSnapshot> {
        snapshotContinuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(of: MixedSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        snapshotContinuation = continuation
        if let snapshot = current() { continuation.yield(snapshot) }
        return stream
    }

    public func current() -> MixedSnapshot? {
        active.map { snapshot(of: $0, at: now()) }
    }

    /// Returns once no start, reattachment, finish, drop or interrupted save is in progress. After the last « Étape suivante »
    /// or « Arrêter », `current()` is `nil` at once while the session is still being saved: wait here before reading its recap.
    public func settled() async {
        guard isTransitioning else { return }
        await withCheckedContinuation { settleWaiters.append($0) }
    }

    private func resumeSettleWaiters() {
        let waiters = settleWaiters
        settleWaiters = []
        waiters.forEach { $0.resume() }
    }

    // MARK: Start

    /// Starts `circuit` (with the loads chosen on the start screen) for the launch's day. Refused while a mixed day is in
    /// progress or its draft waits for recovery. A Health denial or a failed HealthKit workout lets the session go on without it.
    public func start(_ launch: SessionLaunch, circuit: MixedCircuit) async throws {
        guard active == nil, !isTransitioning else { throw MixedSessionError.alreadyRunning }
        guard !circuit.sequence.isEmpty else { throw MixedSessionError.emptyCircuit }
        isTransitioning = true
        defer { isTransitioning = false }
        guard try await drafts.load() == nil else { throw MixedSessionError.alreadyRunning }
        let canWriteHealth = await authorizeHealthWrite() == .authorized
        let sessionID = UUID()
        let startedAt = now()
        var heartRates: AsyncStream<Double>?
        if canWriteHealth { heartRates = try? await recorder.start(sessionID: sessionID, at: startedAt) }
        let draft = MixedDraft(sessionID: sessionID, programID: launch.programID, routineDayID: launch.day?.id,
                               title: launch.title, circuit: circuit, startedAt: startedAt, updatedAt: startedAt)
        let session = ActiveMixed(draft: draft, recordsHealth: heartRates != nil, at: startedAt)
        active = session
        consume(heartRates: heartRates)
        await activity.start(activityState(of: session, at: startedAt))
        // A first draft that was not written does not hold back the start: the next write rewrites it in full. A pause from
        // the Live Activity during the activity start is already in the session's draft.
        do {
            try await drafts.save(active?.draft ?? draft)
        } catch {
            logger.failure("First mixed draft not saved", error)
        }
        publish()
        analytics.track(.mixedSessionStarted(steps: circuit.sequence.count))
        // The first step is announced from the start.
        if preferences.announcesKilometres, let first = circuit.sequence.first {
            await announcer.announce(MixedText.spoken(name: stepName(first.step.exerciseID), step: first.step))
        }
    }

    // MARK: Steps

    /// « Étape suivante »: ends the current step now and announces the next. Ignored less than 2 s after the previous step end
    /// (a double tap), while paused, or without a session. The last step ends the session and saves it.
    public func advance() async {
        let date = now()
        guard var session = active, !isTransitioning, let advanced = MixedTimeline.advancing(session.draft, at: date) else { return }
        session.draft = advanced
        if advanced.stepEnds.count >= advanced.circuit.sequence.count {
            active = nil
            await finish(session, at: date)
            return
        }
        session.lastAdvanceAt = date
        session.generation += 1
        session.markDraftWritten(at: date)
        session.lastActivityUpdate = date
        active = session
        var effects = MixedEffects(generation: session.generation, savesDraft: true, updatesActivity: true)
        if preferences.announcesKilometres {
            let next = advanced.circuit.sequence[advanced.stepEnds.count].step
            effects.texts = [MixedText.spoken(name: stepName(next.exerciseID), step: next)]
        }
        await apply(effects, for: session.sessionID)
        publish()
    }

    /// « Annuler »: puts the last ended step back as current, as if the tap never happened. Only within `undoWindow` of the
    /// tap, and only once per tap.
    public func undo() async {
        let date = now()
        guard var session = active, session.canUndo(at: date), let undone = MixedTimeline.undoing(session.draft) else { return }
        session.draft = undone
        session.lastAdvanceAt = nil
        session.generation += 1
        session.markDraftWritten(at: date)
        session.lastActivityUpdate = date
        active = session
        await apply(MixedEffects(generation: session.generation, savesDraft: true, updatesActivity: true), for: session.sessionID)
        publish()
    }

    // MARK: Pause

    public func pause() async {
        guard var session = active, !session.isPaused else { return }
        let date = now()
        session.draft.pauses.append(RunPause(start: date))
        session.generation += 1
        session.markDraftWritten(at: date)
        session.lastActivityUpdate = date
        active = session
        if session.recordsHealth { await recorder.pause(at: date) }
        await apply(MixedEffects(generation: session.generation, savesDraft: true, updatesActivity: true), for: session.sessionID)
        publish()
    }

    public func resume() async {
        guard var session = active, session.isPaused, let last = session.draft.pauses.indices.last else { return }
        let date = now()
        session.draft.pauses[last].end = date
        session.generation += 1
        session.markDraftWritten(at: date)
        session.lastActivityUpdate = date
        active = session
        if session.recordsHealth { await recorder.resume(at: date) }
        await apply(MixedEffects(generation: session.generation, savesDraft: true, updatesActivity: true), for: session.sessionID)
        publish()
    }

    /// A gesture from the Live Activity: the same rules as on the screen (2 s guard, no advance while paused).
    public func handle(_ control: MixedControl) async {
        switch control {
        case .advance: await advance()
        case .pause: await pause()
        case .resume: await resume()
        }
    }

    // MARK: Authorizations

    private func authorizeHealthWrite() async -> HealthWriteAccess {
        let access = await recorder.writeAccess()
        return access == .notDetermined ? await recorder.requestWriteAccess() : access
    }
}
