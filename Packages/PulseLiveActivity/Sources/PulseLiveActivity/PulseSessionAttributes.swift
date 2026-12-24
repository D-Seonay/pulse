import ActivityKit
import Foundation

/// The Live Activity of the current session (spec M4 §15.3). It only carries the title, dates, the planned next set and the
/// set count: no health data (spec M4 §15.4).
public struct PulseSessionAttributes: ActivityAttributes, Sendable {
    /// What changes during the session. Countdowns start from dates, never from a counter updated every second.
    public struct ContentState: Codable, Hashable, Sendable {
        public var title: String
        public var startedAt: Date
        public var restStartedAt: Date?
        public var restEndsAt: Date?
        /// « Développé couché à la barre · série 2 · 70 kg × 5 »; `nil` after the last set.
        public var nextSet: String?
        /// The set that « Valider » checks off, outside rest; `nil` with no set to validate. Optional: an activity started by a
        /// version from before this button reads back without it.
        public var nextSetID: UUID?
        /// The working sets validated, warm-up excluded. Optional: an activity started by a version from before the set
        /// count reads back without it.
        public var doneSets: Int?
        /// The planned working sets; `nil` or 0 with no planned set, and the progress is not shown.
        public var plannedSets: Int?

        public init(title: String, startedAt: Date, restStartedAt: Date? = nil, restEndsAt: Date? = nil, nextSet: String? = nil,
                    nextSetID: UUID? = nil, doneSets: Int? = nil, plannedSets: Int? = nil) {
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

    /// The session of the activity: at launch, the app ends those that no longer match the current session.
    public var sessionID: UUID

    public init(sessionID: UUID) {
        self.sessionID = sessionID
    }
}
