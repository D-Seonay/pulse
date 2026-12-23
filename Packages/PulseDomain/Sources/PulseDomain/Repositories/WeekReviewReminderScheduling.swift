import Foundation

/// The weekly review reminder: a notification repeated every week, the same day at the same local time, with a
/// title and a body already written.
public struct WeekReviewReminder: Sendable, Equatable {
    /// The day of the week as `Calendar` defines it: 1 for Sunday.
    public var weekday: Int
    public var hour: Int
    public var minute: Int
    public var title: String
    public var body: String

    public init(weekday: Int, hour: Int, minute: Int, title: String, body: String) {
        self.weekday = weekday
        self.hour = hour
        self.minute = minute
        self.title = title
        self.body = body
    }
}

/// Schedules the weekly review reminder. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol WeekReviewReminderScheduling: Sendable {
    /// Replaces the pending reminder with this one; `nil` removes it.
    func replaceWeekReviewReminder(with reminder: WeekReviewReminder?) async
}

/// Fake that keeps the last scheduled reminder and counts replacements.
public actor StubWeekReviewReminderScheduler: WeekReviewReminderScheduling {
    public private(set) var reminder: WeekReviewReminder?
    public private(set) var replaceCount = 0

    public init() {}

    public func replaceWeekReviewReminder(with reminder: WeekReviewReminder?) async {
        self.reminder = reminder
        replaceCount += 1
    }
}
