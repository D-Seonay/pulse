import Foundation

/// What Pulse is allowed to write to Apple Health. Unlike reading, the write state is known.
public enum HealthWriteAccess: Sendable, Equatable {
    /// Never asked: the first recorded session shows the explanation screen (spec M4 §19.5).
    case notDetermined
    case authorized
    case denied
    /// No Apple Health on the device, or no writer plugged in (tests, previews).
    case unavailable
}

/// A workout to write to Apple Health: the session, its start, its end, its estimated energy and, for an activity, its sport.
public struct StrengthWorkoutEntry: Sendable, Equatable {
    public var sessionID: UUID
    public var start: Date
    public var end: Date
    /// In kilocalories; `nil` without a known weight, the energy is then omitted.
    public var energyKcal: Double?
    /// The sport of an activity, written as its Apple Health workout type; `nil`: a strength workout.
    public var activityType: ActivityType?

    public init(sessionID: UUID, start: Date, end: Date, energyKcal: Double?, activityType: ActivityType? = nil) {
        self.sessionID = sessionID
        self.start = start
        self.end = end
        self.energyKcal = energyKcal
        self.activityType = activityType
    }
}

/// Writing sessions to Apple Health (spec M4 §19.5), behind a protocol for tests.
public protocol WorkoutHealthWriting: Sendable {
    func writeAccess() async -> HealthWriteAccess
    /// Shows the system prompt if it was never shown, then returns the state.
    func requestWriteAccess() async -> HealthWriteAccess
    /// Writes the workout and returns its Apple Health identifier.
    func save(_ entry: StrengthWorkoutEntry) async throws -> UUID
    /// Deletes the workout written by Pulse, and its energy; does nothing if it no longer exists.
    func deleteWorkout(id: UUID) async throws
}

/// In-memory fake: access can be set, written and deleted workouts are kept.
public actor StubWorkoutHealthWriter: WorkoutHealthWriting {
    public private(set) var access: HealthWriteAccess
    /// The access that the system prompt grants.
    private let grantedOnRequest: HealthWriteAccess
    public private(set) var requestCount = 0
    public private(set) var saved: [UUID: StrengthWorkoutEntry] = [:]
    public private(set) var deleted: [UUID] = []
    private let failsOnSave: Bool
    private let failsOnDelete: Bool

    public init(access: HealthWriteAccess = .authorized, grantedOnRequest: HealthWriteAccess = .authorized,
                failsOnSave: Bool = false, failsOnDelete: Bool = false) {
        self.access = access
        self.grantedOnRequest = grantedOnRequest
        self.failsOnSave = failsOnSave
        self.failsOnDelete = failsOnDelete
    }

    public func writeAccess() async -> HealthWriteAccess {
        access
    }

    public func requestWriteAccess() async -> HealthWriteAccess {
        requestCount += 1
        if access == .notDetermined { access = grantedOnRequest }
        return access
    }

    public struct Failure: Error {}

    public func save(_ entry: StrengthWorkoutEntry) async throws -> UUID {
        if failsOnSave { throw Failure() }
        let id = UUID()
        saved[id] = entry
        return id
    }

    public func deleteWorkout(id: UUID) async throws {
        if failsOnDelete { throw Failure() }
        saved[id] = nil
        deleted.append(id)
    }
}
