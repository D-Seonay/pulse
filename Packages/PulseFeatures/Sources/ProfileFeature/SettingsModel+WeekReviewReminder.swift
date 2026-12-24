import Foundation
import PulseServices

// MARK: - Week recap

extension SettingsModel {
    /// Turns the week recap reminder on or off: the screen follows right away. Turning it on asks for notification permission
    /// if it has not been given yet; if denied, the link to the iOS settings is shown.
    func setWeekReviewReminderEnabled(_ enabled: Bool) async {
        guard let reminders = environment.weekReviewReminders else { return }
        weekReviewReminder?.enabled = enabled
        await reminders.setEnabled(enabled)
        weekReviewReminder = reminders.settings
        if enabled { await refreshNotificationStatus() }
    }

    /// The reminder time, on Sunday, in minutes after midnight.
    func setWeekReviewReminderMinutes(_ minutes: Int) async {
        guard let reminders = environment.weekReviewReminders else { return }
        weekReviewReminder?.minutes = minutes
        await reminders.setMinutes(minutes)
        weekReviewReminder = reminders.settings
    }
}
