import Foundation

/// A one-off bedtime reminder: one evening, one time, a title and a body already written.
public struct BedtimeReminder: Sendable, Equatable {
    /// Local midnight of the evening concerned: a reminder that rings after midnight stays the previous day's.
    public var evening: Date
    public var fireDate: Date
    public var title: String
    public var body: String

    public init(evening: Date, fireDate: Date, title: String, body: String) {
        self.evening = evening
        self.fireDate = fireDate
        self.title = title
        self.body = body
    }
}

/// Schedules bedtime reminders. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol BedtimeReminderScheduling: Sendable {
    /// Replaces all pending bedtime reminders with these.
    func replaceBedtimeReminders(with reminders: [BedtimeReminder]) async
}

/// Fake that keeps the last scheduled list and counts replacements.
public actor StubBedtimeReminderScheduler: BedtimeReminderScheduling {
    public private(set) var reminders: [BedtimeReminder] = []
    public private(set) var replaceCount = 0

    public init() {}

    public func replaceBedtimeReminders(with reminders: [BedtimeReminder]) async {
        self.reminders = reminders
        replaceCount += 1
    }
}
