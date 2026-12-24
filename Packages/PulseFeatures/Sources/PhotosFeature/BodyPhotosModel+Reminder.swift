import Foundation
import PulseServices

// MARK: - Photo reminder

extension BodyPhotosModel {
    /// The reminder can be set when the section is readable: the photo dates give the next due date.
    public var offersReminder: Bool { reminders != nil }

    /// The date of the most recent photo, from which the next reminder starts.
    var lastPhotoDate: Date? {
        photos.map(\.takenAt).max()
    }

    /// Changes the reminder rhythm and reschedules it from the last photo. Nothing changes while the section is locked.
    public func setReminderInterval(_ interval: BodyPhotoReminderInterval) async {
        guard let reminders, canReadFiles, interval != reminderInterval else { return }
        reminderInterval = interval
        await reminders.setInterval(interval, lastPhoto: lastPhotoDate, now: today)
        await refreshNotificationStatus()
    }

    /// Rereads the notification state in the iOS settings (when the setting appears, on return to the foreground).
    public func refreshNotificationStatus() async {
        notificationsDenied = await reminders?.notificationsDenied() ?? false
    }

    /// A photo added or deleted moves the last date: the reminder starts again from it.
    func rescheduleReminder() async {
        guard let reminders, reminderInterval != .off, canReadFiles else { return }
        await reminders.reschedule(lastPhoto: lastPhotoDate, now: today)
    }
}
