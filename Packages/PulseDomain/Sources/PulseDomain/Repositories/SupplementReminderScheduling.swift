import Foundation

/// A one-off supplement reminder (spec M5 §7): one supplement, one day, one time.
public struct SupplementReminder: Sendable, Equatable {
    public var supplementID: UUID
    /// Local midnight of the reminder's day: the « Pris » action records the intake for that day.
    public var day: Date
    public var fireDate: Date
    public var title: String
    public var body: String

    public init(supplementID: UUID, day: Date, fireDate: Date, title: String, body: String) {
        self.supplementID = supplementID
        self.day = day
        self.fireDate = fireDate
        self.title = title
        self.body = body
    }
}

/// Schedules supplement reminders. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol SupplementReminderScheduling: Sendable {
    /// Replaces all pending supplement reminders with these.
    func replaceSupplementReminders(with reminders: [SupplementReminder]) async
}

/// Fake that keeps the last scheduled list and counts replacements.
public actor StubSupplementReminderScheduler: SupplementReminderScheduling {
    public private(set) var reminders: [SupplementReminder] = []
    public private(set) var replaceCount = 0

    public init() {}

    public func replaceSupplementReminders(with reminders: [SupplementReminder]) async {
        self.reminders = reminders
        replaceCount += 1
    }
}
