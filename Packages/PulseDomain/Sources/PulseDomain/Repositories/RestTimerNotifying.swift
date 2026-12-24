import Foundation

/// Text of the rest end notification. Contains only the exercise name and the planned set.
public struct RestEndMessage: Sendable, Equatable {
    public var title: String
    public var body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

/// Schedules the rest end notification. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol RestTimerNotifying: Sendable {
    /// Replaces the rest end notification with this one, at the given date.
    func scheduleRestEnd(at date: Date, message: RestEndMessage) async
    /// Removes the rest end notification, delivered or pending.
    func cancelRestEnd() async
}

/// Fake that keeps the schedules, in order, and counts cancellations.
public actor StubRestTimerNotifier: RestTimerNotifying {
    /// A recorded schedule.
    public struct Scheduled: Sendable, Equatable {
        public var date: Date
        public var message: RestEndMessage
    }

    public private(set) var scheduled: [Scheduled] = []
    public private(set) var cancelCount = 0

    public init() {}

    public func scheduleRestEnd(at date: Date, message: RestEndMessage) async {
        scheduled.append(Scheduled(date: date, message: message))
    }

    public func cancelRestEnd() async {
        cancelCount += 1
    }
}
