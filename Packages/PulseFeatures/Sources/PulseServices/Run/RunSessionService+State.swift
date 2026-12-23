import Foundation
import PulseDomain

/// The run in progress in this process: the draft (source of truth, written for resuming), the distance computation and the
/// markers for the update rates.
struct ActiveRun {
    var draft: RunDraft
    var builder: RunTrackBuilder
    /// True if a HealthKit workout is running: Health denial or a failed start leave it out.
    var recordsHealth: Bool
    var gps = RunGPSQuality.searching
    /// True as soon as a point has arrived during this run: before that, it is still looking for its signal, it has not lost it.
    var hadFix = false
    /// The last sign of life from location, on the service clock: a point, or the resume after a pause. Silence is counted from
    /// there; `nil` until a point has arrived.
    var lastSignalAt: Date?
    /// The system says the device is still and suspends its points: silence is not a signal loss. A point clears it.
    var isStationary = false
    /// The restarts of the location stream since the last point received.
    var locationRestarts = 0
    /// True when the location stream closed and the restarts are used up: the run continues on time.
    var positionUnavailable = false
    var heartRate: Double?
    var lastDraftWrite: Date
    var lastActivityUpdate: Date
    var lastResumeAt: Date?
    /// The movement from which the last forgotten-run reminder was scheduled.
    var reminderReference: Date
    /// Progress toward the target at the last moving point, so each tier is announced only once.
    var progress: Double?
    /// Advances at each pause and resume: effects computed before no longer apply.
    var generation = 0
    /// The index of the intervals block already announced (the number of blocks once finished); `nil` for a free run. Computed
    /// at creation, at the last write of the draft: a run resumed after a crash does not repeat the current block, but
    /// announces the one it entered while the app was dead.
    var intervalIndex: Int?
    /// The off-target pace announcements, kept for the duration of the run: a run resumed after a crash starts from zero.
    var paceCoach = RunPaceCoach()
    /// The points retained, in moving time, converted as points arrive: a tick does not reconvert the whole run. Everything is
    /// reconverted only when the pauses change.
    private(set) var samples: [RunSegmentSample] = []
    /// The pauses with which `samples` was converted.
    private var samplesPauses: [RunPause] = []

    init(draft: RunDraft, builder: RunTrackBuilder? = nil, recordsHealth: Bool, at date: Date) {
        self.draft = draft
        self.builder = builder ?? RunTrackBuilder(startedAt: draft.startedAt)
        self.recordsHealth = recordsHealth
        lastDraftWrite = date
        lastActivityUpdate = date
        lastResumeAt = draft.pauses.last?.end
        reminderReference = draft.startedAt
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        progress = draft.launch.targetProgress(movingSeconds: moving, distanceMeters: distance)
        reminderReference = movementReference
        refreshSamples()
        intervalIndex = intervalProgress(at: min(max(draft.updatedAt, draft.startedAt), date)).map { Self.index(of: $0) }
    }

    var sessionID: UUID { draft.sessionID }

    var isPaused: Bool { draft.pauses.last.map { $0.end == nil } ?? false }

    /// `nil` without location: the run has only its time.
    var distance: Double? { draft.locationDenied ? nil : builder.distanceMeters }

    /// The last movement, the last resume or the first retained point (the start otherwise): the builder does not count the
    /// point that opens a segment.
    var movementReference: Date {
        let firstFix = builder.accepted.first?.timestamp ?? draft.startedAt
        return max(builder.lastMovementAt ?? firstFix, lastResumeAt ?? draft.startedAt, draft.startedAt)
    }

    /// Forgetting is watched (reminder, « Terminer » alert) only with location and at least one retained point: without a
    /// sufficiently accurate point (approximate position, no signal), nothing says the runner has stopped moving, and the run
    /// would only stop at its start.
    var watchesForgetting: Bool {
        !draft.locationDenied && !builder.accepted.isEmpty
    }

    /// True when the signal already received no longer gives a point: the state went back to searching.
    var signalLost: Bool {
        gps == .searching && hadFix
    }

    /// Goes back to searching for the signal if no point has arrived since `RunSessionService.signalLostAfter`; true if the
    /// state has just changed. A run still waiting for its first point is already searching. Nothing is inferred from silence
    /// during a pause or when the system says the device is still: it then suspends its points without the signal being lost.
    mutating func dropSignalIfSilent(at date: Date) -> Bool {
        guard gps != .searching, !isPaused, !isStationary, let lastSignalAt,
              date.timeIntervalSince(lastSignalAt) >= RunSessionService.signalLostAfter else { return false }
        gps = .searching
        return true
    }

    /// True as long as a guided intervals session is not finished, based on the last announced block.
    var isRunningIntervals: Bool {
        guard let index = intervalIndex, let workout = draft.launch.intervals else { return false }
        return index < workout.blocks.count
    }

    /// Converts to moving time the points retained since the last time; all of them, if the pauses changed. Call after each
    /// point, pause or resume.
    mutating func refreshSamples() {
        let accepted = builder.accepted.count
        if samplesPauses != draft.pauses || samples.count > accepted {
            samples = []
            samplesPauses = draft.pauses
        }
        guard samples.count < accepted else { return }
        samples += builder.segmentSamples(pauses: draft.pauses, from: samples.count)
    }

    /// The points in moving time: those already converted if they are up to date, otherwise converted again.
    private var currentSamples: [RunSegmentSample] {
        guard samplesPauses == draft.pauses, samples.count == builder.accepted.count else {
            return builder.segmentSamples(pauses: draft.pauses)
        }
        return samples
    }

    /// Where the intervals session is at `date`; `nil` for a free run. Without location, distance blocks wait for
    /// « Bloc suivant ».
    func intervalProgress(at date: Date) -> IntervalProgress? {
        guard let workout = draft.launch.intervals else { return nil }
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        let samples = draft.locationDenied ? [] : currentSamples
        return IntervalTimeline.progress(of: workout, samples: samples, skips: draft.intervalSkips, movingSeconds: moving)
    }

    /// The announcement due if the intervals session changed block since the last time; empty otherwise. When several blocks
    /// passed at once, only the last one is announced.
    mutating func intervalEvents(at date: Date) -> [RunAnnouncementEvent] {
        guard let progress = intervalProgress(at: date) else { return [] }
        let index = Self.index(of: progress)
        guard index != intervalIndex else { return [] }
        intervalIndex = index
        return [.interval(progress)]
    }

    private static func index(of progress: IntervalProgress) -> Int {
        progress.current?.index ?? progress.blockCount
    }

    /// The pace announcement due at `date`, if there is a target and a distance; empty otherwise. Call only when nothing else
    /// needs to be said: it covers neither a km nor a block.
    mutating func paceEvents(at date: Date) -> [RunAnnouncementEvent] {
        guard let target = draft.launch.paceTarget, distance != nil else { return [] }
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        let alert = paceCoach.alert(target: target, reading: paceReading(target, at: date, moving: moving), movingSeconds: moving)
        return alert.map { [.pace($0)] } ?? []
    }

    /// The pace of the current km for a steady run; for intervals, that of the current effort since its start.
    private func paceReading(_ target: RunPaceTarget, at date: Date, moving: Double) -> RunPaceReading {
        switch target.kind {
        case .steady:
            return .steady(pace: builder.currentKilometerPace(pauses: draft.pauses, at: date))
        case .effort:
            guard let progress = intervalProgress(at: date), let current = progress.current, current.block.kind == .effort,
                  progress.hasDistance else { return .idle }
            let elapsed = moving - current.startSeconds
            let effort = RunIntervalEffort(repetition: current.block.repetition, seconds: elapsed,
                                           distanceMeters: progress.coveredMeters(of: current))
            return .effort(index: current.index, elapsed: elapsed, pace: effort.paceSecondsPerKm)
        }
    }

    /// The draft is written now: it is dated and the rate marker goes back to `date`.
    mutating func markDraftWritten(at date: Date) {
        draft.updatedAt = date
        lastDraftWrite = date
    }

    /// The announcements due at the point with timestamp `date`: km passed, half target, target reached.
    mutating func announcementEvents(kilometer: Int?, at date: Date) -> [RunAnnouncementEvent] {
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        let progress = draft.launch.targetProgress(movingSeconds: moving, distanceMeters: distance)
        let splits = kilometer == nil ? [] : builder.splits(pauses: draft.pauses, end: date)
        // The announced time is that of the km crossing, the sum of the per-km times, not that of the point that crossed it.
        let crossing = kilometer.map { passed in splits.prefix(passed).reduce(0) { $0 + $1.seconds } } ?? moving
        let events = RunAnnouncementEvent.events(
            kilometer: kilometer, splits: splits, movingSeconds: crossing, previousProgress: self.progress, progress: progress)
        self.progress = progress
        return events
    }
}

extension RunSessionService {
    func snapshot(of active: ActiveRun, at date: Date) -> RunSnapshot {
        let pauses = active.draft.pauses
        let moving = RunClock.movingSeconds(from: active.draft.startedAt, pauses: pauses, at: date)
        let distance = active.distance
        return RunSnapshot(
            sessionID: active.sessionID, launch: active.draft.launch, startedAt: active.draft.startedAt, pauses: pauses,
            isPaused: active.isPaused, movingSeconds: moving, distanceMeters: distance,
            currentKilometerPace: distance == nil ? nil : active.builder.currentKilometerPace(pauses: pauses, at: date),
            averagePace: distance == nil ? nil : active.builder.averagePace(pauses: pauses, at: date),
            heartRate: active.heartRate,
            targetProgress: active.draft.launch.targetProgress(movingSeconds: moving, distanceMeters: distance), gps: active.gps,
            locationDenied: active.draft.locationDenied, interval: active.intervalProgress(at: date),
            signalLost: active.signalLost, positionUnavailable: active.positionUnavailable)
    }

    /// While moving, the system timer starts at `date − temps en mouvement`; during a pause, the time is frozen.
    ///
    /// Staleness slides: `activityStaleAfter` after this update. While the run goes on, points or the keep-alive tick push it
    /// back; after a forced stop of the app, the activity shows as interrupted instead of letting the timer run. No staleness
    /// during a pause (nothing runs). Still or without location, the app can be suspended without the run stopping: staleness
    /// is pushed back (`stationaryActivityStaleAfter`, `unlocatedActivityStaleAfter`, #291).
    func activityState(of active: ActiveRun, at date: Date) -> RunActivityState {
        let pauses = active.draft.pauses
        let moving = RunClock.movingSeconds(from: active.draft.startedAt, pauses: pauses, at: date)
        let staleAfter: TimeInterval? = if active.isPaused {
            nil
        } else if active.draft.locationDenied {
            Self.unlocatedActivityStaleAfter
        } else if active.isStationary {
            Self.stationaryActivityStaleAfter
        } else {
            Self.activityStaleAfter
        }
        return RunActivityState(
            sessionID: active.sessionID, title: active.draft.launch.title,
            timerStart: active.isPaused ? nil : date.addingTimeInterval(-moving), frozenElapsedSeconds: Int(moving),
            distanceMeters: active.distance,
            averagePaceSecondsPerKm: active.distance == nil ? nil : active.builder.averagePace(pauses: pauses, at: date),
            isPaused: active.isPaused, interval: activityInterval(of: active, moving: moving, at: date),
            staleDate: staleAfter.map { date.addingTimeInterval($0) })
    }

    /// The current block for the Live Activity, with its expected end excluding pauses if it is measured in time; `nil` for a
    /// free run or a finished intervals session.
    private func activityInterval(of active: ActiveRun, moving: Double, at date: Date) -> RunActivityInterval? {
        guard let progress = active.intervalProgress(at: date), let current = progress.current else { return nil }
        let endsAt = active.isPaused ? nil : progress.remainingSeconds(at: moving).map { date.addingTimeInterval($0) }
        return RunActivityInterval(block: current.block, repetitions: progress.repetitions, endsAt: endsAt)
    }
}

/// What a change of the run must do outside the actor.
struct RunEffects {
    /// The pause generation of the run when the effects were computed.
    var generation: Int
    var texts: [String] = []
    var savesDraft = false
    var updatesActivity = false
    var reminder: ReminderChange?
}

enum ReminderChange {
    case schedule(Date)
    case cancel
}
