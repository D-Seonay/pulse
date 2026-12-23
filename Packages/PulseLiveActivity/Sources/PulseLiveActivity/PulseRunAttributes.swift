import ActivityKit
import Foundation

/// The Live Activity of the current run. It only carries the title, the time, the filtered GPS distance, the average pace and the
/// current block of guided intervals: no health data (M8 boundary), never the heart rate.
public struct PulseRunAttributes: ActivityAttributes, Sendable {
    /// What changes during the run: the fields of `RunActivityState`, except the identifier, carried by the attributes. Moving
    /// time starts from `timerStart` (system timer); when paused, `frozenElapsedSeconds` is shown frozen.
    public struct ContentState: Codable, Hashable, Sendable {
        public var title: String
        /// Start of the running stopwatch; `nil` when paused.
        public var timerStart: Date?
        public var frozenElapsedSeconds: Int
        public var distanceMeters: Double?
        public var averagePaceSecondsPerKm: Int?
        public var isPaused: Bool
        /// The current block of guided intervals, flattened (the package does not depend on the domain): its kind
        /// (`IntervalBlockKind.rawValue`), its rank, the number of efforts, its length in seconds or meters and, for a
        /// timed block that is not paused, its planned end. All `nil` for a free run.
        public var intervalKind: String?
        public var intervalRepetition: Int?
        public var intervalRepetitions: Int?
        public var intervalSeconds: Int?
        public var intervalMeters: Int?
        public var intervalEndsAt: Date?

        public init(title: String, timerStart: Date? = nil, frozenElapsedSeconds: Int = 0, distanceMeters: Double? = nil,
                    averagePaceSecondsPerKm: Int? = nil, isPaused: Bool = false, intervalKind: String? = nil,
                    intervalRepetition: Int? = nil, intervalRepetitions: Int? = nil, intervalSeconds: Int? = nil,
                    intervalMeters: Int? = nil, intervalEndsAt: Date? = nil) {
            self.title = title
            self.timerStart = timerStart
            self.frozenElapsedSeconds = frozenElapsedSeconds
            self.distanceMeters = distanceMeters
            self.averagePaceSecondsPerKm = averagePaceSecondsPerKm
            self.isPaused = isPaused
            self.intervalKind = intervalKind
            self.intervalRepetition = intervalRepetition
            self.intervalRepetitions = intervalRepetitions
            self.intervalSeconds = intervalSeconds
            self.intervalMeters = intervalMeters
            self.intervalEndsAt = intervalEndsAt
        }
    }

    /// The run of the activity: at launch, the app ends those that no longer match the current run.
    public var sessionID: UUID

    public init(sessionID: UUID) {
        self.sessionID = sessionID
    }
}
