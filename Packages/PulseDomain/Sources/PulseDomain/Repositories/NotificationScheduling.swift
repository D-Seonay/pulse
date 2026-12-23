import Foundation

/// Schedules the morning score notification. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol NotificationScheduling: Sendable {
    /// Replaces the morning score notification, delivered or pending, with this one: right away when `fireDate` is nil
    /// or past, otherwise at that time. A single identifier: a replaced pending notification never rings.
    func scheduleMorningScore(_ message: MorningScoreMessage, at fireDate: Date?) async
    /// Removes the morning score notification, delivered or pending.
    func cancelMorningScore() async
}

public extension NotificationScheduling {
    /// The morning score notification, delivered right away.
    func scheduleMorningScore(_ message: MorningScoreMessage) async {
        await scheduleMorningScore(message, at: nil)
    }
}

/// Fake that keeps the scheduled messages and their time (`nil`: right away), in order, and counts cancellations.
public actor StubNotificationScheduler: NotificationScheduling {
    public private(set) var scheduled: [MorningScoreMessage] = []
    /// The time of each message of `scheduled`, at the same index; `nil` for an immediate send.
    public private(set) var fireDates: [Date?] = []
    public private(set) var cancelCount = 0

    public init() {}

    public func scheduleMorningScore(_ message: MorningScoreMessage, at fireDate: Date?) async {
        scheduled.append(message)
        fireDates.append(fireDate)
    }

    public func cancelMorningScore() async {
        cancelCount += 1
    }
}
