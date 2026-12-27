import ActivityKit
import Foundation

/// The Live Activity of the mixed day in progress (run → station → run…). It carries the current step, its own timer, the total
/// and the next step: no health data, never the heart rate.
public struct PulseMixedAttributes: ActivityAttributes, Sendable {
    /// What changes during the session: the fields of `MixedActivityState` except the identifier, carried by the attributes
    /// (flattened: the package does not depend on the domain). Timers run from their start date (system timers); when paused,
    /// the frozen seconds are shown.
    public struct ContentState: Codable, Hashable, Sendable {
        public var title: String
        public var stepTitle: String
        public var stepDetail: String
        /// 1-based, over the whole sequence.
        public var stepNumber: Int
        public var stepCount: Int
        /// `nil` on the last step.
        public var nextTitle: String?
        /// Start of the running total, pauses removed; `nil` when paused.
        public var totalTimerStart: Date?
        /// Start of the running step timer, pauses removed; `nil` when paused.
        public var stepTimerStart: Date?
        public var frozenTotalSeconds: Int
        public var frozenStepSeconds: Int
        public var isPaused: Bool
        /// Every step is done and both times are stopped: the app saves the session a few seconds later. Read as `false`
        /// from a state written before the field existed.
        public var isFinished: Bool

        public init(title: String, stepTitle: String, stepDetail: String, stepNumber: Int, stepCount: Int, nextTitle: String? = nil,
                    totalTimerStart: Date? = nil, stepTimerStart: Date? = nil, frozenTotalSeconds: Int = 0,
                    frozenStepSeconds: Int = 0, isPaused: Bool = false, isFinished: Bool = false) {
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
        }
    }

    /// The session of the activity: at launch, the app ends those that no longer match the current one.
    public var sessionID: UUID

    public init(sessionID: UUID) {
        self.sessionID = sessionID
    }
}

/// A state written before `isFinished` existed (an activity started by the previous version of the app) still decodes.
extension PulseMixedAttributes.ContentState {
    fileprivate enum CodingKeys: String, CodingKey {
        case title, stepTitle, stepDetail, stepNumber, stepCount, nextTitle, totalTimerStart, stepTimerStart
        case frozenTotalSeconds, frozenStepSeconds, isPaused, isFinished
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title)
        stepTitle = try container.decode(String.self, forKey: .stepTitle)
        stepDetail = try container.decode(String.self, forKey: .stepDetail)
        stepNumber = try container.decode(Int.self, forKey: .stepNumber)
        stepCount = try container.decode(Int.self, forKey: .stepCount)
        nextTitle = try container.decodeIfPresent(String.self, forKey: .nextTitle)
        totalTimerStart = try container.decodeIfPresent(Date.self, forKey: .totalTimerStart)
        stepTimerStart = try container.decodeIfPresent(Date.self, forKey: .stepTimerStart)
        frozenTotalSeconds = try container.decode(Int.self, forKey: .frozenTotalSeconds)
        frozenStepSeconds = try container.decode(Int.self, forKey: .frozenStepSeconds)
        isPaused = try container.decode(Bool.self, forKey: .isPaused)
        isFinished = try container.decodeIfPresent(Bool.self, forKey: .isFinished) ?? false
    }
}
