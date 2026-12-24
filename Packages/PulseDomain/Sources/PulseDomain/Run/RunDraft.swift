import Foundation

/// The state of a run in progress, written regularly so it can be resumed after an interruption.
public struct RunDraft: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var launch: RunLaunch
    public var startedAt: Date
    public var pauses: [RunPause]
    /// Raw points, before filtering and simplification.
    public var points: [RunTrackPoint]
    /// Heart rates delivered by the HealthKit session; they stay local (M8 boundary).
    public var heartRates: [Double]
    /// True if location was denied: the run goes on without a track.
    public var locationDenied: Bool
    /// The workout already written to Health by a finish whose recording failed: the resume reuses it instead of writing a second
    /// one. Absent from older drafts.
    public var healthKitUUID: UUID?
    /// True if HealthKit kept the workout to write it at unlock: it is never written a second time.
    /// False for older drafts.
    public var healthWriteDeferred: Bool
    /// The « Bloc suivant » gestures of the intervals, each with the block it ends: the current block is recomputed this way after
    /// a crash. Empty for older drafts.
    public var intervalSkips: [RunIntervalSkip]
    public var updatedAt: Date

    public init(sessionID: UUID, launch: RunLaunch, startedAt: Date, pauses: [RunPause] = [],
                points: [RunTrackPoint] = [], heartRates: [Double] = [], locationDenied: Bool = false,
                healthKitUUID: UUID? = nil, healthWriteDeferred: Bool = false, intervalSkips: [RunIntervalSkip] = [], updatedAt: Date) {
        self.sessionID = sessionID
        self.launch = launch
        self.startedAt = startedAt
        self.pauses = pauses
        self.points = points
        self.heartRates = heartRates
        self.locationDenied = locationDenied
        self.healthKitUUID = healthKitUUID
        self.healthWriteDeferred = healthWriteDeferred
        self.intervalSkips = intervalSkips
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID, launch, startedAt, pauses, points, heartRates, locationDenied, healthKitUUID, healthWriteDeferred, intervalSkips,
             updatedAt
    }

    /// A draft written before `healthWriteDeferred` or `intervalSkips` were added reads back without them; gestures written without
    /// their block read back without a block (see `RunIntervalSkip`).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionID = try container.decode(UUID.self, forKey: .sessionID)
        launch = try container.decode(RunLaunch.self, forKey: .launch)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        pauses = try container.decode([RunPause].self, forKey: .pauses)
        points = try container.decode([RunTrackPoint].self, forKey: .points)
        heartRates = try container.decode([Double].self, forKey: .heartRates)
        locationDenied = try container.decode(Bool.self, forKey: .locationDenied)
        healthKitUUID = try container.decodeIfPresent(UUID.self, forKey: .healthKitUUID)
        healthWriteDeferred = try container.decodeIfPresent(Bool.self, forKey: .healthWriteDeferred) ?? false
        intervalSkips = try container.decodeIfPresent([RunIntervalSkip].self, forKey: .intervalSkips) ?? []
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

/// A « Bloc suivant » gesture: the block it ends (its index in `IntervalWorkout.blocks`) and the moment of the gesture, in moving
/// time (s). The gesture only ends that block, and only if it was not already finished: a gesture made just after the end of a
/// block does not skip the next one. In JSON, `{"block": 3, "seconds": 95.5}`.
///
/// The first interval drafts kept only the moment, a single number: `blockIndex` is then `nil`, and the gesture ends the current
/// block at that moment, as before.
public struct RunIntervalSkip: Sendable, Equatable, Codable {
    public var blockIndex: Int?
    public var seconds: Double

    public init(blockIndex: Int?, seconds: Double) {
        self.blockIndex = blockIndex
        self.seconds = seconds
    }

    private enum CodingKeys: String, CodingKey {
        case blockIndex = "block"
        case seconds
    }

    public init(from decoder: any Decoder) throws {
        if let seconds = try? decoder.singleValueContainer().decode(Double.self) {
            self.init(blockIndex: nil, seconds: seconds)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(blockIndex: try container.decodeIfPresent(Int.self, forKey: .blockIndex),
                  seconds: try container.decode(Double.self, forKey: .seconds))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(blockIndex, forKey: .blockIndex)
        try container.encode(seconds, forKey: .seconds)
    }
}
