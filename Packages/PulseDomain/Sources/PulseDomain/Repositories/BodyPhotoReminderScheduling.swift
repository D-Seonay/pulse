import Foundation

/// Schedules the reminder to take body photos again: neutral local notifications, with no image or word that reveals the subject
/// on the Lock Screen. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol BodyPhotoReminderScheduling: Sendable {
    /// Replaces the pending body photo reminders with one reminder at each of these dates; no date removes them all.
    /// Those already received also leave the notification center.
    func replaceBodyPhotoReminders(at dates: [Date]) async
    /// The number of body photo reminders still pending.
    func pendingBodyPhotoReminderCount() async -> Int
}

/// Fake that keeps the last scheduled dates and counts replacements.
public actor StubBodyPhotoReminderScheduler: BodyPhotoReminderScheduling {
    public private(set) var dates: [Date] = []
    public private(set) var replaceCount = 0

    public init() {}

    public func replaceBodyPhotoReminders(at dates: [Date]) async {
        self.dates = dates
        replaceCount += 1
    }

    public func pendingBodyPhotoReminderCount() async -> Int {
        dates.count
    }

    /// Simulates all deadlines passing: nothing is pending anymore.
    public func deliverAll() {
        dates = []
    }
}
