import Foundation

public enum SessionKind: String, Sendable, Codable, CaseIterable {
    case strength
    case run
    case ride
    /// A sport logged by hand (Pilates, golf, swimming...): its type is in `WorkoutSession.activityType`.
    case activity
}

public enum SessionSource: String, Sendable, Codable, CaseIterable {
    case pulse
    case appleHealth
    case hevy
}

public enum SessionStatus: String, Sendable, Codable, CaseIterable {
    case inProgress
    case completed
    case abandoned
}

/// Kind of an adjustment produced by the engine (spec V1 §6.5, format set by spec M2 §5.3).
public enum AdjustmentKind: String, Sendable, Codable, CaseIterable {
    case volume
    case rpeCap
    case rest
    case load
    case replaceWithMobility
    case suggestRest
    case swapIntervalsForEasy
    /// Fewer reps in guided intervals.
    case lighterIntervals
    /// A long run shortened (reduced duration or distance target).
    case shorterRun
    case deload
    /// The intensification week of a block (#247): target RPE raised. An older version of the app skips this adjustment
    /// when reading (`CodableColumn.decodeList`).
    case blockIntensification
}

/// An adjustment named with its reason in French at the time it was generated.
public struct SessionAdjustment: Sendable, Equatable, Codable {
    public var kind: AdjustmentKind
    public var reason: String
    public var value: Double?

    public init(kind: AdjustmentKind, reason: String, value: Double? = nil) {
        self.kind = kind
        self.reason = reason
        self.value = value
    }
}

/// A session: Pulse strength training, or a run / ride read from Apple Health (spec M2 §5.3).
public struct WorkoutSession: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var startedAt: Date
    public var endedAt: Date?
    public var kind: SessionKind
    public var source: SessionSource
    public var status: SessionStatus
    public var programID: UUID?
    public var routineDayID: UUID?
    public var title: String
    public var appliedAdjustments: [SessionAdjustment]
    public var refusedAdjustments: [SessionAdjustment]
    public var overallRPE: Double?
    public var note: String?
    public var tonnageKg: Double
    public var durationMinutes: Double?
    public var distanceMeters: Double?
    public var averageHeartRate: Double?
    public var estimatedRPE: Double?
    public var healthKitUUID: String?
    public var exerciseNotes: [ExerciseNote]
    public var sets: [WorkoutSet]
    /// The sport of an activity (`SessionKind.activity`); `nil` for every other kind.
    public var activityType: ActivityType?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), startedAt: Date, endedAt: Date? = nil, kind: SessionKind, source: SessionSource,
                status: SessionStatus, programID: UUID? = nil, routineDayID: UUID? = nil, title: String,
                appliedAdjustments: [SessionAdjustment] = [], refusedAdjustments: [SessionAdjustment] = [],
                overallRPE: Double? = nil, note: String? = nil, tonnageKg: Double = 0, durationMinutes: Double? = nil,
                distanceMeters: Double? = nil, averageHeartRate: Double? = nil, estimatedRPE: Double? = nil,
                healthKitUUID: String? = nil, exerciseNotes: [ExerciseNote] = [], sets: [WorkoutSet] = [],
                activityType: ActivityType? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.kind = kind
        self.source = source
        self.status = status
        self.programID = programID
        self.routineDayID = routineDayID
        self.title = title
        self.appliedAdjustments = appliedAdjustments
        self.refusedAdjustments = refusedAdjustments
        self.overallRPE = overallRPE
        self.note = note
        self.tonnageKg = tonnageKg
        self.durationMinutes = durationMinutes
        self.distanceMeters = distanceMeters
        self.averageHeartRate = averageHeartRate
        self.estimatedRPE = estimatedRPE
        self.healthKitUUID = healthKitUUID
        self.exerciseNotes = exerciseNotes
        self.sets = sets
        self.activityType = activityType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension WorkoutSession {
    /// The session without its sets: what `WorkoutRepository.sessionHeaders(from:to:)` returns.
    public var header: WorkoutSession {
        var header = self
        header.sets = []
        return header
    }

    /// True for a session done during an applied deload (spec M6 §10): its loads, lowered by 10%, are neither an
    /// achieved level (plateau) nor a reference for the loads suggested afterwards. A declined deload does not count: the
    /// session was done at the usual loads.
    public var isDeloaded: Bool {
        Self.isDeloaded(applied: appliedAdjustments)
    }

    /// The same reading on the applied adjustments alone, for callers that do not load the whole session.
    public static func isDeloaded(applied adjustments: [SessionAdjustment]) -> Bool {
        adjustments.contains { $0.kind == .deload }
    }
}
