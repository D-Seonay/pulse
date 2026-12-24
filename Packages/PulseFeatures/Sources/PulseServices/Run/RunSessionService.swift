import Foundation
import PulseDomain

/// Drives a run: HealthKit workout, GPS points, distance and time per km, voice announcements, Live Activity, resume draft,
/// forgotten-run reminder and final save (spec V2a §4 and §5).
///
/// The injected clock decides the rates (draft, Live Activity, forgotten run); the points' timestamps feed the distance
/// computation. Points and heart rate arrive through streams consumed in tasks that the service keeps and cancels at the end.
public actor RunSessionService {
    /// With no movement outside pauses for this long, the run is probably forgotten.
    public static let forgottenAfter: TimeInterval = 30 * 60
    /// Minimum gap between two writes of the draft as points arrive.
    public static let draftInterval: TimeInterval = 10
    /// Minimum gap between two Live Activity updates as points arrive, excluding a km crossing.
    public static let activityInterval: TimeInterval = 15
    /// The rate of ticks during a guided intervals session: a timed block ends to the second, even without a GPS point. Once
    /// the intervals session is finished, ticks go back to `draftInterval`.
    public static let intervalTick: TimeInterval = 1
    /// With no GPS point for this long, the signal is considered lost: the state goes back to searching (issue #206).
    public static let signalLostAfter: TimeInterval = 10
    /// The Live Activity is stale if nothing has updated it for this long: eight update intervals, so that a system slowdown
    /// does not wrongly report it as interrupted.
    public static let activityStaleAfter: TimeInterval = 120
    /// While still, the system suspends points and can suspend the app (#291): the activity then waits for the forgotten-run
    /// reminder before reporting itself interrupted.
    public static let stationaryActivityStaleAfter: TimeInterval = forgottenAfter
    /// Without location, nothing keeps the app awake in the background and the timer must run on its own (#291): the
    /// activity is reported interrupted only after four hours without update, not left running until the system's 8 hours.
    public static let unlocatedActivityStaleAfter: TimeInterval = 4 * 3_600
    /// The waits before each restart of the location stream closed by the system: three tries, then the run continues on time.
    static let locationRestartDelays: [TimeInterval] = [5, 15, 30]
    /// The forgotten-run reminder is rescheduled only if the last movement advanced by more than this.
    static let reminderStep: TimeInterval = 60

    let recorder: any RunWorkoutRecording
    let location: any RunLocationTracking
    let announcer: any RunAnnouncing
    let activity: any RunActivityControlling
    let reminders: any RunReminderScheduling
    let drafts: any RunDraftStore
    let workouts: any WorkoutRepository
    let tracks: any RunTrackRepository
    let profiles: any ProfileRepository
    let preferences: any RunPreferencesStore
    /// The cache of best segments, filled as soon as the run ends from the raw points and the pauses.
    let bestEfforts: (any RunBestEffortStore)?
    /// Anonymous usage statistics: a run started or saved (docs/analytics.md).
    let analytics: any AnalyticsTracking
    let spokenText: @Sendable (RunAnnouncementEvent) -> String
    let now: @Sendable () -> Date
    let calendar: Calendar
    let keepAliveTicks: @Sendable (TimeInterval) -> AsyncStream<Void>
    /// The wait before a location restart; tests do not sleep.
    let restartDelay: @Sendable (TimeInterval) async -> Void

    /// The run in progress in this process.
    var run: ActiveRun?
    /// True during a start or a reattachment, which other calls do not interrupt.
    var isTransitioning = false
    var pointTask: Task<Void, Never>?
    var heartRateTask: Task<Void, Never>?
    var keepAliveTask: Task<Void, Never>?
    /// The pending location restart, after the system closed the stream.
    var locationRestartTask: Task<Void, Never>?
    /// The rate of the running keep-alive task; `nil` without a run.
    var keepAliveInterval: TimeInterval?
    var previewTask: Task<Void, Never>?
    var previewContinuation: AsyncStream<RunGPSQuality>.Continuation?
    /// Advances at each preview stop: a preview that was waiting for location to start knows it was stopped.
    var previewGeneration = 0
    var snapshotContinuation: AsyncStream<RunSnapshot>.Continuation?

    /// Points, heart rates and ticks handled since creation, so tests wait for their handling without an arbitrary delay.
    var handledPointCount = 0
    var handledHeartRateCount = 0
    var handledTickCount = 0
    private var waiters: [(waiter: HandledWaiter, continuation: CheckedContinuation<Void, Never>)] = []

    public init(recorder: any RunWorkoutRecording, location: any RunLocationTracking, announcer: any RunAnnouncing,
                activity: any RunActivityControlling, reminders: any RunReminderScheduling, drafts: any RunDraftStore,
                workouts: any WorkoutRepository, tracks: any RunTrackRepository, profiles: any ProfileRepository,
                preferences: any RunPreferencesStore, spokenText: @escaping @Sendable (RunAnnouncementEvent) -> String,
                now: @escaping @Sendable () -> Date, calendar: Calendar,
                keepAliveTicks: @escaping @Sendable (TimeInterval) -> AsyncStream<Void> = RunSessionService.periodicTicks(every:),
                restartDelay: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) },
                bestEfforts: (any RunBestEffortStore)? = nil, analytics: any AnalyticsTracking = NoAnalytics()) {
        self.bestEfforts = bestEfforts
        self.analytics = analytics
        self.recorder = recorder
        self.location = location
        self.announcer = announcer
        self.activity = activity
        self.reminders = reminders
        self.drafts = drafts
        self.workouts = workouts
        self.tracks = tracks
        self.profiles = profiles
        self.preferences = preferences
        self.spokenText = spokenText
        self.now = now
        self.calendar = calendar
        self.keepAliveTicks = keepAliveTicks
        self.restartDelay = restartDelay
    }

    /// A tick every `interval` seconds, until the stream is dropped.
    public static func periodicTicks(every interval: TimeInterval) -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(interval))
                    guard !Task.isCancelled else { break }
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Run screen

    /// A single subscriber, the run screen: a new call ends the previous stream. The stream returns the current state right
    /// away, then a state at each point, heart rate, pause or resume; it ends with the run.
    public func snapshots() -> AsyncStream<RunSnapshot> {
        snapshotContinuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(of: RunSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        snapshotContinuation = continuation
        if let snapshot = current() { continuation.yield(snapshot) }
        return stream
    }

    public func current() -> RunSnapshot? {
        run.map { snapshot(of: $0, at: now()) }
    }

    // MARK: Start screen

    /// Start screen: starts location and returns the signal quality (`ready` at ≤ 20 m); stopped by `start` or
    /// `cancelPreview()`. With location denied, the stream ends right away. The preview does not keep location in the
    /// background: leaving the app on the start screen does not show the location arrow.
    ///
    /// A start or a reattachment during the waits keeps location for its run: the preview ends without touching it.
    /// A stop while waiting for authorization (screen closed) wins: location does not start afterward.
    public func gpsPreview() async -> AsyncStream<RunGPSQuality> {
        let (stream, continuation) = AsyncStream.makeStream(of: RunGPSQuality.self)
        await stopPreview()
        let generation = previewGeneration
        guard run == nil, !isTransitioning, await authorizeLocation() == .authorized,
              generation == previewGeneration, run == nil, !isTransitioning else {
            continuation.finish()
            return stream
        }
        continuation.yield(.searching)
        previewContinuation = continuation
        let points = await location.start(keepsRunningInBackground: false)
        // Stopped while waiting (start, cancel, another preview): whoever stopped it also stopped location.
        // A run reattached in the meantime restarted its own, which must not be stopped.
        guard generation == previewGeneration, run == nil else {
            if generation == previewGeneration { previewContinuation = nil }
            continuation.finish()
            return stream
        }
        previewTask = Task {
            var last = RunGPSQuality.searching
            for await event in points {
                guard case .point(let point) = event else { continue }
                let quality = RunGPSQuality(accuracy: point.horizontalAccuracy)
                guard quality != last else { continue }
                continuation.yield(quality)
                last = quality
            }
            continuation.finish()
        }
        return stream
    }

    public func cancelPreview() async {
        await stopPreview()
    }

    /// True if location is allowed but only approximate: no point is accurate enough for the distance.
    public func isLocationApproximate() async -> Bool {
        guard await location.authorization() == .authorized else { return false }
        return await location.isAccuracyReduced()
    }

    // MARK: Start

    public func start(_ launch: RunLaunch) async throws -> RunSnapshot {
        guard run == nil, !isTransitioning else { throw RunSessionError.alreadyRunning }
        isTransitioning = true
        defer { isTransitioning = false }
        guard try await drafts.load() == nil else { throw RunSessionError.alreadyRunning }
        let locationDenied = await authorizeLocation() != .authorized
        let canWriteHealth = await authorizeHealthWrite() == .authorized
        await stopPreview()

        let sessionID = UUID()
        let startedAt = now()
        // A Health denial or a failed HealthKit workout lets the run go on without it: the run stays recorded in Pulse.
        var heartRates: AsyncStream<Double>?
        if canWriteHealth { heartRates = try? await recorder.start(sessionID: sessionID, at: startedAt) }
        var points: AsyncStream<RunLocationEvent>?
        if !locationDenied { points = await location.start(keepsRunningInBackground: true) }
        let draft = RunDraft(sessionID: sessionID, launch: launch, startedAt: startedAt, locationDenied: locationDenied,
                             updatedAt: startedAt)
        let active = ActiveRun(draft: draft, recordsHealth: heartRates != nil, at: startedAt)
        run = active
        consume(points: points, heartRates: heartRates)

        await activity.start(activityState(of: active, at: startedAt))
        // A first draft that was not written does not hold back the start: the next save, 10 s later, rewrites it in full.
        do {
            try await drafts.save(draft)
        } catch {
            logger.failure("Premier brouillon de course non enregistré", error)
        }
        // No forgotten-run reminder at start: it waits for the first retained point (see `ActiveRun.watchesForgetting`).
        publish()
        analytics.track(.runStarted(type: launch.runType?.rawValue ?? "free"))
        // The first block of a guided intervals session is announced from the start.
        if preferences.announcesKilometres, let progress = active.intervalProgress(at: startedAt) {
            await announcer.announce(spokenText(.interval(progress)))
        }
        return current() ?? snapshot(of: active, at: startedAt)
    }

    // MARK: Pause

    public func pause() async {
        guard var active = run, !active.isPaused else { return }
        let date = now()
        active.draft.pauses.append(RunPause(start: date))
        active.paceCoach.pause()
        active.builder.breakSegment()
        active.refreshSamples()
        active.generation += 1
        active.markDraftWritten(at: date)
        active.lastActivityUpdate = date
        run = active
        if active.recordsHealth { await recorder.pause(at: date) }
        await apply(RunEffects(generation: active.generation, savesDraft: true, updatesActivity: true, reminder: .cancel),
                    for: active.sessionID)
        publish()
    }

    public func resume() async {
        guard var active = run, active.isPaused, let last = active.draft.pauses.indices.last else { return }
        let date = now()
        active.draft.pauses[last].end = date
        active.builder.breakSegment()
        active.refreshSamples()
        active.generation += 1
        // Movement restarts from the resume: forgetting never triggers right after.
        active.lastResumeAt = date
        // GPS silence is counted from the resume: during a pause, nothing is inferred from it.
        if active.lastSignalAt != nil { active.lastSignalAt = date }
        active.reminderReference = date
        active.markDraftWritten(at: date)
        active.lastActivityUpdate = date
        run = active
        if active.recordsHealth { await recorder.resume(at: date) }
        let reminder: ReminderChange? = active.watchesForgetting ? .schedule(date.addingTimeInterval(Self.forgottenAfter)) : nil
        await apply(RunEffects(generation: active.generation, savesDraft: true, updatesActivity: true, reminder: reminder),
                    for: active.sessionID)
        publish()
    }

    // MARK: Intervals

    /// « Bloc suivant »: ends block `index` of the intervals session now, the one the screen shows, and announces the next. The
    /// gesture is kept in the draft with its block, so the current block survives a crash. No effect if this block is already
    /// finished (the screen was a second late), during a pause, for a free run, or at the very moment the block starts.
    public func skipIntervalBlock(index: Int) async {
        let date = now()
        guard var active = run, !active.isPaused, let current = active.intervalProgress(at: date)?.current,
              current.index == index else { return }
        let moving = RunClock.movingSeconds(from: active.draft.startedAt, pauses: active.draft.pauses, at: date)
        guard moving > current.startSeconds else { return }
        active.draft.intervalSkips.append(RunIntervalSkip(blockIndex: index, seconds: moving))
        let events = active.intervalEvents(at: date)
        active.markDraftWritten(at: date)
        active.lastActivityUpdate = date
        run = active
        refreshKeepAlive()
        var effects = RunEffects(generation: active.generation, savesDraft: true, updatesActivity: true)
        if preferences.announcesKilometres { effects.texts = events.map(spokenText) }
        await apply(effects, for: active.sessionID)
        publish()
    }

    // MARK: Forgetting

    /// The last movement if the run has not moved for 30 min, excluding pauses; `nil` without location or while no point is
    /// retained, since GPS then says nothing about movement.
    public func forgottenEnd() async -> Date? {
        guard let active = run, !active.isPaused, active.watchesForgetting else { return nil }
        let reference = active.movementReference
        return now().timeIntervalSince(reference) >= Self.forgottenAfter ? reference : nil
    }
}

extension RunSessionService {
    // MARK: States

    func publish() {
        guard let snapshot = current() else { return }
        snapshotContinuation?.yield(snapshot)
    }

    func endSnapshots() {
        snapshotContinuation?.finish()
        snapshotContinuation = nil
    }

    // MARK: Authorizations

    func authorizeLocation() async -> RunLocationAuthorization {
        let state = await location.authorization()
        return state == .notDetermined ? await location.requestAuthorization() : state
    }

    private func authorizeHealthWrite() async -> HealthWriteAccess {
        let access = await recorder.writeAccess()
        return access == .notDetermined ? await recorder.requestWriteAccess() : access
    }

    /// Stops the preview. The generation advances even without a registered preview: a preview still waiting for authorization
    /// does not start location afterward.
    func stopPreview() async {
        previewGeneration += 1
        guard previewTask != nil || previewContinuation != nil else { return }
        previewTask?.cancel()
        previewTask = nil
        previewContinuation?.finish()
        previewContinuation = nil
        await location.stop()
    }

    // MARK: Tests

    /// Waits until `points` points, `heartRates` heart rates and `ticks` ticks have been handled since the service was created.
    func waitUntilHandled(points: Int = 0, heartRates: Int = 0, ticks: Int = 0) async {
        let waiter = HandledWaiter(points: points, heartRates: heartRates, ticks: ticks)
        guard !isReached(waiter) else { return }
        await withCheckedContinuation { continuation in
            waiters.append((waiter, continuation))
        }
    }

    private func isReached(_ waiter: HandledWaiter) -> Bool {
        handledPointCount >= waiter.points && handledHeartRateCount >= waiter.heartRates && handledTickCount >= waiter.ticks
    }

    func resumeWaiters() {
        let isReady = { (entry: (waiter: HandledWaiter, continuation: CheckedContinuation<Void, Never>)) in
            self.isReached(entry.waiter)
        }
        let ready = waiters.filter(isReady)
        waiters.removeAll(where: isReady)
        ready.forEach { $0.continuation.resume() }
    }
}

private struct HandledWaiter {
    var points: Int
    var heartRates: Int
    var ticks: Int
}
