import Foundation

/// A one-off check-in reminder: one morning, one time, a title and a body already written.
public struct CheckInReminder: Sendable, Equatable {
    /// Local midnight of the requested check-in day.
    public var day: Date
    public var fireDate: Date
    public var title: String
    public var body: String

    public init(day: Date, fireDate: Date, title: String, body: String) {
        self.day = day
        self.fireDate = fireDate
        self.title = title
        self.body = body
    }
}

/// Schedules check-in reminders. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol CheckInReminderScheduling: Sendable {
    /// Replaces all pending check-in reminders with these; `clearDelivered` also removes those already received (today's
    /// check-in is done, or the reminder no longer applies).
    func replaceCheckInReminders(with reminders: [CheckInReminder], clearDelivered: Bool) async
}

/// Fake that keeps the last scheduled list and counts replacements.
public actor StubCheckInReminderScheduler: CheckInReminderScheduling {
    public private(set) var reminders: [CheckInReminder] = []
    public private(set) var replaceCount = 0
    public private(set) var clearedDelivered = false

    public init() {}

    public func replaceCheckInReminders(with reminders: [CheckInReminder], clearDelivered: Bool) async {
        self.reminders = reminders
        replaceCount += 1
        clearedDelivered = clearDelivered
    }
}
