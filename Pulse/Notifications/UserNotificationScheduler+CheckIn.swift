import Foundation
import PulseDomain
import PulseServices
import UserNotifications

// MARK: - Check-in

/// The daily check-in reminder for those without a watch: « Comment tu te sens ? », with three quick answers that record the check-in
/// without opening the app; tapped, it opens Today.
extension UserNotificationScheduler: CheckInReminderScheduling {
    /// The start of a check-in reminder's identifier, followed by the day.
    static let checkInPrefix = "fr.seonay.pulse.check-in."
    static let checkInCategory = "fr.seonay.pulse.check-in"
    /// The start of a quick answer's identifier, followed by `CheckInQuickAnswer.rawValue`.
    static let checkInAnswerPrefix = "fr.seonay.pulse.check-in.answer."
    static let checkInDayKey = "checkInDay"
    /// The reminder's civil day, « 2026-11-20 » (#216); `checkInDayKey` is still written for an earlier version.
    static let checkInCivilDayKey = "checkInCivilDay"

    /// The category of check-in reminders, with its three answers: to register at launch.
    static var checkInCategories: Set<UNNotificationCategory> {
        let actions = CheckInQuickAnswer.allCases.map { answer in
            UNNotificationAction(identifier: checkInAnswerPrefix + answer.rawValue, title: answer.title, options: [])
        }
        return [UNNotificationCategory(identifier: checkInCategory, actions: actions, intentIdentifiers: [])]
    }

    /// The quick answer of an action; `nil` for another action.
    static func checkInAnswer(fromAction identifier: String) -> CheckInQuickAnswer? {
        guard identifier.hasPrefix(checkInAnswerPrefix) else { return nil }
        return CheckInQuickAnswer(rawValue: String(identifier.dropFirst(checkInAnswerPrefix.count)))
    }

    /// Removes the pending check-in reminders (and the delivered ones if `clearDelivered`), then schedules these, at local time.
    func replaceCheckInReminders(with reminders: [CheckInReminder], clearDelivered: Bool) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.checkInPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        if clearDelivered {
            let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(Self.checkInPrefix) }
            center.removeDeliveredNotifications(withIdentifiers: delivered)
        }
        let calendar = Calendar.current
        for reminder in reminders {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(identifier: Self.checkInIdentifier(reminder, calendar: calendar),
                                                content: Self.checkInContent(reminder, calendar: calendar),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            await center.addLogged(request)
        }
    }

    /// « fr.seonay.pulse.check-in.2026-11-20 ».
    static func checkInIdentifier(_ reminder: CheckInReminder, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: reminder.day)
        return checkInPrefix + String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func checkInContent(_ reminder: CheckInReminder, calendar: Calendar = .current) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.categoryIdentifier = checkInCategory
        content.userInfo = [NotificationRouter.linkKey: AppLink.today.rawValue, checkInDayKey: reminder.day.timeIntervalSince1970,
                            checkInCivilDayKey: ReminderDay.key(for: reminder.day, calendar: calendar)]
        return content
    }
}
