import Foundation

/// What the mixed-day Live Activity shows: the current step, its own timer, the total and the next step.
public struct MixedActivityState: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var title: String
    /// « Course », « SkiErg ».
    public var stepTitle: String
    /// « 1 km », « 1000 m · 102 kg ».
    public var stepDetail: String
    /// 1-based, over the whole sequence.
    public var stepNumber: Int
    public var stepCount: Int
    /// `nil` on the last step.
    public var nextTitle: String?
    /// Start of the total timer, pauses removed; `nil` when paused.
    public var totalTimerStart: Date?
    /// Start of the current step's timer, pauses removed; `nil` when paused.
    public var stepTimerStart: Date?
    /// The total to show frozen, when paused.
    public var frozenTotalSeconds: Int
    /// The current step's time to show frozen, when paused.
    public var frozenStepSeconds: Int
    public var isPaused: Bool
    /// Every step is done and both times are stopped: the session is saved once « Annuler » expires.
    public var isFinished: Bool
    /// Without an update by then, the activity says it was interrupted, as for a run. `nil` when paused.
    public var staleDate: Date?

    public init(sessionID: UUID, title: String, stepTitle: String, stepDetail: String, stepNumber: Int, stepCount: Int,
                nextTitle: String? = nil, totalTimerStart: Date? = nil, stepTimerStart: Date? = nil, frozenTotalSeconds: Int = 0,
                frozenStepSeconds: Int = 0, isPaused: Bool = false, isFinished: Bool = false, staleDate: Date? = nil) {
        self.sessionID = sessionID
        self.title = title
        self.stepTitle = stepTitle
        self.stepDetail = stepDetail
        self.stepNumber = stepNumber
        self.stepCount = stepCount
        self.nextTitle = nextTitle
        self.totalTimerStart = totalTimerStart
        self.stepTimerStart = stepTimerStart
        self.frozenTotalSeconds = frozenTotalSeconds
        self.frozenStepSeconds = frozenStepSeconds
        self.isPaused = isPaused
        self.isFinished = isFinished
        self.staleDate = staleDate
    }
}

/// Drives the Live Activity of the mixed day in progress. Implemented by the app on top of ActivityKit.
public protocol MixedActivityControlling: Sendable {
    func start(_ state: MixedActivityState) async
    func update(_ state: MixedActivityState) async
    func end() async
    /// Ends every mixed-day Live Activity, those of an interrupted process included.
    func endAll() async
    /// Ends every mixed-day Live Activity with its last state shown as interrupted: a button pressed with no session left to
    /// drive (the process died and its draft cannot be resumed).
    func endInterrupted() async
}
