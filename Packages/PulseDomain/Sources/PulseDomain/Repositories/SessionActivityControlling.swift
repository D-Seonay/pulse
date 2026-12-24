import Foundation

/// What the session Live Activity shows. Contains only the title, durations, the next planned set and the count of
/// working sets.
public struct SessionActivityState: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var title: String
    public var startedAt: Date
    public var restStartedAt: Date?
    public var restEndsAt: Date?
    public var nextSet: String?
    /// The set that the « Valider » button of the activity checks: the next set, when it has its values. `nil` with no set to
    /// validate or for a missing value, which only the app can enter.
    public var nextSetID: UUID?
    /// The working sets validated, warm-up excluded, like « Séries » at the top of the live session screen.
    public var doneSets: Int
    /// The planned working sets; 0 for a session with no sets, which shows no progress.
    public var plannedSets: Int

    public init(
        sessionID: UUID,
        title: String,
        startedAt: Date,
        restStartedAt: Date? = nil,
        restEndsAt: Date? = nil,
        nextSet: String? = nil,
        nextSetID: UUID? = nil,
        doneSets: Int = 0,
        plannedSets: Int = 0
    ) {
        self.sessionID = sessionID
        self.title = title
        self.startedAt = startedAt
        self.restStartedAt = restStartedAt
        self.restEndsAt = restEndsAt
        self.nextSet = nextSet
        self.nextSetID = nextSetID
        self.doneSets = doneSets
        self.plannedSets = plannedSets
    }
}

/// Drives the Live Activity of the session in progress. Implemented by the app on top of ActivityKit.
public protocol SessionActivityControlling: Sendable {
    /// Starts the session Live Activity.
    func start(_ state: SessionActivityState) async
    /// Updates the Live Activity in progress.
    func update(_ state: SessionActivityState) async
    /// Ends the Live Activity in progress.
    func end() async
    /// Ends all session Live Activities, except the one of `sessionID` if given.
    func endAll(except sessionID: UUID?) async
}

/// Fake that keeps the received states (start then updates), in order, and counts ends.
public actor StubSessionActivityController: SessionActivityControlling {
    public private(set) var states: [SessionActivityState] = []
    public private(set) var endCount = 0
    public private(set) var endAllCalls: [UUID?] = []

    public init() {}

    public func start(_ state: SessionActivityState) async {
        states.append(state)
    }

    public func update(_ state: SessionActivityState) async {
        states.append(state)
    }

    public func end() async {
        endCount += 1
    }

    public func endAll(except sessionID: UUID?) async {
        endAllCalls.append(sessionID)
    }
}
