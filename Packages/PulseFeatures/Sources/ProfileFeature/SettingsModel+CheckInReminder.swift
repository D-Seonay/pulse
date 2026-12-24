import Foundation
import PulseServices

// MARK: - Rappel de check-in

extension SettingsModel {
    /// Turns the check-in reminder on or off: the screen follows right away. Turning it on asks for notification permission if
    /// it has not been given yet; if denied, the link to the iOS settings is shown.
    func setCheckInReminderEnabled(_ enabled: Bool) async {
        guard let service = environment.checkInReminders else { return }
        checkInReminder?.enabled = enabled
        await service.setEnabled(enabled)
        checkInReminder = service.settings
        if enabled { await refreshNotificationStatus() }
    }

    /// The reminder time; `nil`: at the usual wake-up time.
    func setCheckInReminderMinutes(_ minutes: Int?) async {
        guard let service = environment.checkInReminders else { return }
        checkInReminder?.chosenMinutes = minutes
        await service.setChosenMinutes(minutes)
        checkInReminder = service.settings
    }
}
