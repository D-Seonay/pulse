import Foundation

public enum RunLocationAuthorization: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
}

/// Location during the run, behind a protocol for tests. Implemented by the app on top of CoreLocation.
public protocol RunLocationTracking: Sendable {
    func authorization() async -> RunLocationAuthorization
    /// Shows the system prompt if it was never shown, then returns the state.
    func requestAuthorization() async -> RunLocationAuthorization
    /// True if only approximate location is allowed (« Position exacte » turned off in settings): the points, too imprecise, are
    /// never kept.
    func isAccuracyReduced() async -> Bool
    /// Starts tracking; the stream returns each delivered point and the states without a point (stationary, unavailable), until
    /// `stop()`. `keepsRunningInBackground` keeps tracking with the screen locked or the app in the background (the location arrow
    /// shows): for a run, never for the start preview. A new start with background during tracking (GPS restarted in the middle of
    /// a run) keeps what already holds the background and only restarts the positions (`RunBackgroundSessionStep`).
    func start(keepsRunningInBackground: Bool) async -> AsyncStream<RunLocationEvent>
    func stop() async
}

/// Fake: the state is set, the points are pushed by hand into the stream opened by `start()`.
public actor StubRunLocationTracker: RunLocationTracking {
    public private(set) var state: RunLocationAuthorization
    private let grantedOnRequest: RunLocationAuthorization
    public private(set) var requestCount = 0
    public private(set) var startCount = 0
    /// `keepsRunningInBackground` of each start, in order.
    public private(set) var backgroundStarts: [Bool] = []
    public private(set) var stopCount = 0
    public private(set) var accuracyReduced: Bool
    private var continuation: AsyncStream<RunLocationEvent>.Continuation?

    public init(state: RunLocationAuthorization = .authorized, grantedOnRequest: RunLocationAuthorization = .authorized,
                accuracyReduced: Bool = false) {
        self.state = state
        self.grantedOnRequest = grantedOnRequest
        self.accuracyReduced = accuracyReduced
    }

    public func isAccuracyReduced() async -> Bool {
        accuracyReduced
    }

    /// « Position exacte » turned off or restored in settings.
    public func setAccuracyReduced(_ reduced: Bool) {
        accuracyReduced = reduced
    }

    public func authorization() async -> RunLocationAuthorization {
        state
    }

    public func requestAuthorization() async -> RunLocationAuthorization {
        requestCount += 1
        if state == .notDetermined { state = grantedOnRequest }
        return state
    }

    public func start(keepsRunningInBackground: Bool) async -> AsyncStream<RunLocationEvent> {
        startCount += 1
        backgroundStarts.append(keepsRunningInBackground)
        continuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(of: RunLocationEvent.self)
        self.continuation = continuation
        return stream
    }

    public func stop() async {
        stopCount += 1
        continuation?.finish()
        continuation = nil
    }

    /// Delivers a point to the open stream; no effect if tracking is not started.
    public func push(_ point: RunTrackPoint) {
        continuation?.yield(.point(point))
    }

    /// Delivers a state without a point (stationary, position unavailable) to the open stream.
    public func push(event: RunLocationEvent) {
        continuation?.yield(event)
    }

    /// The system closes the stream without a stop being requested (location turned off in the middle of a run).
    public func endStream() {
        continuation?.finish()
        continuation = nil
    }
}

/// A run workout to write to Apple Health.
public struct RunWorkoutEntry: Sendable, Equatable {
    public var sessionID: UUID
    public var start: Date
    public var end: Date
    public var pauses: [RunPause]
    /// The filtered GPS distance, and only that; `nil` without a track.
    public var distanceMeters: Double?
    /// Points kept by the filter, not simplified.
    public var route: [RunTrackPoint]

    public init(sessionID: UUID, start: Date, end: Date, pauses: [RunPause] = [], distanceMeters: Double? = nil,
                route: [RunTrackPoint] = []) {
        self.sessionID = sessionID
        self.start = start
        self.end = end
        self.pauses = pauses
        self.distanceMeters = distanceMeters
        self.route = route
    }
}

/// HealthKit accepted the workout without writing it right away (locked iPhone): it will write it by itself at unlock.
/// The workout must therefore not be written a second time.
public struct RunWorkoutWriteDeferred: Error, Equatable {
    public init() {}
}

/// The HealthKit session of the run, behind a protocol for tests. Implemented by PulseHealth.
public protocol RunWorkoutRecording: Sendable {
    func writeAccess() async -> HealthWriteAccess
    /// Shows the system prompt if it was never shown, then returns the state.
    func requestWriteAccess() async -> HealthWriteAccess
    /// Starts the HealthKit session; the stream returns heart rate if the session delivers it.
    func start(sessionID: UUID, at date: Date) async throws -> AsyncStream<Double>
    func pause(at date: Date) async
    func resume(at date: Date) async
    /// Ends the current session and writes the workout; `nil` if there is no live session. Throws
    /// `RunWorkoutWriteDeferred` if HealthKit will write the workout later.
    func finish(_ entry: RunWorkoutEntry) async throws -> UUID?
    /// Writes a workout without a live session (interrupted run); returns the one already written for the same run if it exists.
    /// Throws `RunWorkoutWriteDeferred` if HealthKit will write it later.
    func save(_ entry: RunWorkoutEntry) async throws -> UUID
    /// Deletes the workout written by Pulse and its track; no effect if it no longer exists.
    func deleteWorkout(id: UUID) async throws
    /// Deletes the workout Pulse wrote for the run `sessionID`, found by its external identifier: the one HealthKit wrote at
    /// unlock, with no identifier known to Pulse. No effect if it does not exist.
    func deleteWorkout(forRun sessionID: UUID) async throws
    func discard() async
    /// Reattaches a session the system kept after a crash; true if it is still running.
    func recoverActiveSession() async -> Bool
}

/// In-memory fake: access is set, calls and written workouts are kept.
public actor StubRunWorkoutRecorder: RunWorkoutRecording {
    public private(set) var access: HealthWriteAccess
    private let grantedOnRequest: HealthWriteAccess
    public private(set) var requestCount = 0
    public private(set) var started: [(sessionID: UUID, date: Date)] = []
    public private(set) var pauseDates: [Date] = []
    public private(set) var resumeDates: [Date] = []
    public private(set) var finished: [RunWorkoutEntry] = []
    public private(set) var saved: [UUID: RunWorkoutEntry] = [:]
    public private(set) var deletedWorkouts: [UUID] = []
    /// The runs whose workout was looked up by external identifier to be deleted.
    public private(set) var deletedRunWorkouts: [UUID] = []
    public private(set) var discardCount = 0
    /// The workouts left to HealthKit for later, by `finish` or `save`.
    public private(set) var deferred: [RunWorkoutEntry] = []
    /// True between `start` and `finish` / `discard`, or after a successful resume.
    public private(set) var hasLiveSession: Bool
    private let recoverable: Bool
    private let failsOnStart: Bool
    private let failsOnWrite: Bool
    private let failsOnFinish: Bool
    private let defersWrite: Bool
    private var heartRates: AsyncStream<Double>.Continuation?

    public struct Failure: Error {}

    public init(access: HealthWriteAccess = .authorized, grantedOnRequest: HealthWriteAccess = .authorized,
                hasLiveSession: Bool = false, recoverable: Bool = false, failsOnStart: Bool = false,
                failsOnWrite: Bool = false, failsOnFinish: Bool = false, defersWrite: Bool = false) {
        self.access = access
        self.grantedOnRequest = grantedOnRequest
        self.hasLiveSession = hasLiveSession
        self.recoverable = recoverable
        self.failsOnStart = failsOnStart
        self.failsOnWrite = failsOnWrite
        self.failsOnFinish = failsOnFinish
        self.defersWrite = defersWrite
    }

    public func writeAccess() async -> HealthWriteAccess {
        access
    }

    public func requestWriteAccess() async -> HealthWriteAccess {
        requestCount += 1
        if access == .notDetermined { access = grantedOnRequest }
        return access
    }

    public func start(sessionID: UUID, at date: Date) async throws -> AsyncStream<Double> {
        if failsOnStart { throw Failure() }
        started.append((sessionID, date))
        hasLiveSession = true
        heartRates?.finish()
        let (stream, continuation) = AsyncStream.makeStream(of: Double.self)
        heartRates = continuation
        return stream
    }

    public func pause(at date: Date) async {
        pauseDates.append(date)
    }

    public func resume(at date: Date) async {
        resumeDates.append(date)
    }

    public func finish(_ entry: RunWorkoutEntry) async throws -> UUID? {
        guard hasLiveSession else { return nil }
        if failsOnWrite || failsOnFinish { throw Failure() }
        hasLiveSession = false
        heartRates?.finish()
        heartRates = nil
        if defersWrite {
            deferred.append(entry)
            throw RunWorkoutWriteDeferred()
        }
        finished.append(entry)
        return UUID()
    }

    public func save(_ entry: RunWorkoutEntry) async throws -> UUID {
        if failsOnWrite { throw Failure() }
        if defersWrite {
            deferred.append(entry)
            throw RunWorkoutWriteDeferred()
        }
        let id = UUID()
        saved[id] = entry
        return id
    }

    public func deleteWorkout(id: UUID) async throws {
        saved[id] = nil
        deletedWorkouts.append(id)
    }

    public func deleteWorkout(forRun sessionID: UUID) async throws {
        deferred.removeAll { $0.sessionID == sessionID }
        deletedRunWorkouts.append(sessionID)
    }

    public func discard() async {
        discardCount += 1
        hasLiveSession = false
        heartRates?.finish()
        heartRates = nil
    }

    public func recoverActiveSession() async -> Bool {
        if recoverable { hasLiveSession = true }
        return hasLiveSession
    }

    /// The live session stops outside Pulse (the system ended it): `finish` no longer finds it.
    public func loseLiveSession() {
        hasLiveSession = false
    }

    /// Delivers a heart rate to the open stream; no effect without a live session.
    public func pushHeartRate(_ bpm: Double) {
        heartRates?.yield(bpm)
    }
}

/// The voice announcements of the run, behind a protocol for tests.
public protocol RunAnnouncing: Sendable {
    func announce(_ text: String) async
}

/// Fake that keeps the announced texts, in order.
public actor StubRunAnnouncer: RunAnnouncing {
    public private(set) var announcements: [String] = []

    public init() {}

    public func announce(_ text: String) async {
        announcements.append(text)
    }
}

/// What the run Live Activity shows.
public struct RunActivityState: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var title: String
    /// Start of the moving timer; `nil` when paused.
    public var timerStart: Date?
    /// Moving duration to show frozen, when paused.
    public var frozenElapsedSeconds: Int
    public var distanceMeters: Double?
    public var averagePaceSecondsPerKm: Int?
    public var isPaused: Bool
    /// The current block of a guided intervals run; `nil` for a free run or finished intervals.
    public var interval: RunActivityInterval?
    /// Without an update by then, the activity is stale: it says it was interrupted instead of letting the timer run for a run that
    /// nothing records anymore (app force-quit). Each update pushes it back. `nil` when paused, where nothing runs, and without
    /// location, where nothing keeps the app awake in the background.
    public var staleDate: Date?

    public init(sessionID: UUID, title: String, timerStart: Date? = nil, frozenElapsedSeconds: Int = 0,
                distanceMeters: Double? = nil, averagePaceSecondsPerKm: Int? = nil, isPaused: Bool = false,
                interval: RunActivityInterval? = nil, staleDate: Date? = nil) {
        self.sessionID = sessionID
        self.title = title
        self.timerStart = timerStart
        self.frozenElapsedSeconds = frozenElapsedSeconds
        self.distanceMeters = distanceMeters
        self.averagePaceSecondsPerKm = averagePaceSecondsPerKm
        self.isPaused = isPaused
        self.interval = interval
        self.staleDate = staleDate
    }
}

/// The interval block shown by the Live Activity: the block, the number of efforts and, for a timed block outside a pause, its
/// planned end (system countdown).
public struct RunActivityInterval: Sendable, Equatable, Codable {
    public var block: IntervalBlock
    public var repetitions: Int
    /// `nil` when paused or for a distance block.
    public var endsAt: Date?

    public init(block: IntervalBlock, repetitions: Int, endsAt: Date? = nil) {
        self.block = block
        self.repetitions = repetitions
        self.endsAt = endsAt
    }
}

/// Drives the Live Activity of the current run. Implemented by the app on top of ActivityKit.
public protocol RunActivityControlling: Sendable {
    func start(_ state: RunActivityState) async
    func update(_ state: RunActivityState) async
    func end() async
    /// Ends all run Live Activities.
    func endAll() async
}

/// Fake that keeps the received states (start then updates), in order, and counts the ends.
public actor StubRunActivityController: RunActivityControlling {
    public private(set) var states: [RunActivityState] = []
    public private(set) var endCount = 0
    public private(set) var endAllCount = 0

    public init() {}

    public func start(_ state: RunActivityState) async {
        states.append(state)
    }

    public func update(_ state: RunActivityState) async {
        states.append(state)
    }

    public func end() async {
        endCount += 1
    }

    public func endAll() async {
        endAllCount += 1
    }
}

/// The « course oubliée » reminder, behind a protocol for tests.
public protocol RunReminderScheduling: Sendable {
    func scheduleForgotten(at date: Date) async
    func cancelForgotten() async
}

/// Fake that keeps the scheduled dates and counts the cancellations.
public actor StubRunReminderScheduler: RunReminderScheduling {
    public private(set) var scheduled: [Date] = []
    public private(set) var cancelCount = 0

    public init() {}

    public func scheduleForgotten(at date: Date) async {
        scheduled.append(date)
    }

    public func cancelForgotten() async {
        cancelCount += 1
    }
}
