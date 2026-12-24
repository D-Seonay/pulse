import Foundation
import PulseDomain

/// The state of the GPS signal: no point, points too inaccurate, or « Prêt » (accuracy ≤ 20 m).
public enum RunGPSQuality: Sendable, Equatable {
    case searching
    case weak
    case ready

    init(accuracy: Double) {
        self = accuracy >= 0 && accuracy <= RunTrackBuilder.readyAccuracy ? .ready : .weak
    }
}

/// What the run screen shows. The moving time is the one at publication: the screen recomputes it every second from
/// `startedAt` and `pauses`.
public struct RunSnapshot: Sendable, Equatable {
    public var sessionID: UUID
    public var launch: RunLaunch
    public var startedAt: Date
    public var pauses: [RunPause]
    public var isPaused: Bool
    public var movingSeconds: Double
    /// `nil` if location is denied.
    public var distanceMeters: Double?
    public var currentKilometerPace: Int?
    public var averagePace: Int?
    /// The last heart rate delivered by the HealthKit workout; it stays local (M8 boundary).
    public var heartRate: Double?
    public var targetProgress: Double?
    public var gps: RunGPSQuality
    public var locationDenied: Bool
    /// Where the guided intervals session is; `nil` for a free run.
    public var interval: IntervalProgress?
    /// True when the signal, already received during this run, no longer gives a point: `gps` went back to searching and the
    /// distance no longer advances (issue #206). False while the run waits for its first point.
    public var signalLost: Bool
    /// True when the location stream closed and could not be restarted: the run continues on time, with no promise that the
    /// distance comes back.
    public var positionUnavailable: Bool

    public init(sessionID: UUID, launch: RunLaunch, startedAt: Date, pauses: [RunPause], isPaused: Bool, movingSeconds: Double,
                distanceMeters: Double?, currentKilometerPace: Int?, averagePace: Int?, heartRate: Double?,
                targetProgress: Double?, gps: RunGPSQuality, locationDenied: Bool, interval: IntervalProgress? = nil,
                signalLost: Bool = false, positionUnavailable: Bool = false) {
        self.sessionID = sessionID
        self.launch = launch
        self.startedAt = startedAt
        self.pauses = pauses
        self.isPaused = isPaused
        self.movingSeconds = movingSeconds
        self.distanceMeters = distanceMeters
        self.currentKilometerPace = currentKilometerPace
        self.averagePace = averagePace
        self.heartRate = heartRate
        self.targetProgress = targetProgress
        self.gps = gps
        self.locationDenied = locationDenied
        self.interval = interval
        self.signalLost = signalLost
        self.positionUnavailable = positionUnavailable
    }
}

/// A run left as a draft at launch: alive on the HealthKit side (to reattach) or interrupted (to save).
public struct RunRecoveryOffer: Sendable, Equatable {
    public var sessionID: UUID
    /// Distance replayed from the draft; `nil` if location was denied.
    public var distanceMeters: Double?
    /// The time at which the run will end if it is saved: its last movement, not a point while stopped.
    public var lastPointAt: Date
    public var isStillRecording: Bool

    public init(sessionID: UUID, distanceMeters: Double?, lastPointAt: Date, isStillRecording: Bool) {
        self.sessionID = sessionID
        self.distanceMeters = distanceMeters
        self.lastPointAt = lastPointAt
        self.isStillRecording = isStillRecording
    }
}

/// A saved run, for the recap: the session and its track (`nil` without a retained GPS point).
public struct RunRecapData: Sendable, Equatable {
    public var session: WorkoutSession
    public var track: RunTrack?

    public init(session: WorkoutSession, track: RunTrack?) {
        self.session = session
        self.track = track
    }
}

public enum RunSessionError: Error, Equatable {
    /// A run is already in progress, or a draft is waiting to be resumed.
    case alreadyRunning
    /// No run in progress, or session not found.
    case noRun
}
