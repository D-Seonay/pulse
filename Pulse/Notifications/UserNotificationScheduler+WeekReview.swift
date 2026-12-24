import Foundation
import PulseDomain
import UserNotifications

// MARK: - Week review

/// The week review reminder: a notification repeated every Sunday at the chosen time, with generic text; tapped, it opens the
/// review of the week that is ending.
extension UserNotificationScheduler: WeekReviewReminderScheduling {
    /// A single identifier: the rescheduled reminder replaces the previous one.
    static let weekReviewIdentifier = "fr.seonay.pulse.week-review"

    /// Removes the pending reminder, then schedules this one, repeated every week at local time; `nil` only removes it.
    func replaceWeekReviewReminder(with reminder: WeekReviewReminder?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.weekReviewIdentifier])
        guard let reminder else { return }
        let request = UNNotificationRequest(identifier: Self.weekReviewIdentifier, content: Self.weekReviewContent(reminder),
                                            trigger: Self.weekReviewTrigger(reminder))
        await center.addLogged(request)
    }

    /// The day of the week and the time, without a date: the trigger comes back every week.
    static func weekReviewTrigger(_ reminder: WeekReviewReminder) -> UNCalendarNotificationTrigger {
        var components = DateComponents()
        components.weekday = reminder.weekday
        components.hour = reminder.hour
        components.minute = reminder.minute
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
    }

    /// No category or button: tapped, it opens the review.
    static func weekReviewContent(_ reminder: WeekReviewReminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.weekReview.rawValue]
        return content
    }
}
