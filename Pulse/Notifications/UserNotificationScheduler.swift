import Foundation
import PulseDomain
import PulseServices
import UserNotifications

/// The morning score notification, sent right away, the rest end one, the supplement reminders, the bedtime ones, the forgotten run
/// one, the body photos one, and the removal of Pulse's notifications. The check-in reminder and the week review one are in their
/// extensions.
struct UserNotificationScheduler: NotificationScheduling, NotificationCanceling, RestTimerNotifying, SupplementReminderScheduling,
    BedtimeReminderScheduling, RunReminderScheduling, BodyPhotoReminderScheduling {
    static let morningScoreIdentifier = "fr.seonay.pulse.morning-score"
    /// A single identifier: each new rest replaces the previous one's notification.
    static let restTimerIdentifier = "fr.seonay.pulse.rest-timer"
    /// The start of a supplement reminder's identifier, followed by the supplement's identifier and the day.
    static let supplementPrefix = "fr.seonay.pulse.supplement."
    static let supplementCategory = "fr.seonay.pulse.supplement"
    /// The « Pris » action, which records the intake without opening the app.
    static let supplementTakeAction = "fr.seonay.pulse.supplement.take"
    static let supplementIDKey = "supplementID"
    static let supplementDayKey = "day"
    /// The reminder's civil day, « 2026-11-20 » (#216): `supplementDayKey`, an absolute instant, changes day with the time zone.
    /// It is still written for an earlier version that would reread the notification.
    static let supplementCivilDayKey = "civilDay"
    /// The start of a bedtime reminder's identifier, followed by the day of the evening concerned.
    static let bedtimePrefix = "fr.seonay.pulse.bedtime."
    /// A single identifier: each postponement of the reminder replaces the previous one.
    static let runForgottenIdentifier = "fr.seonay.pulse.run-forgotten"
    /// The start of a body photos reminder's identifier, followed by its rank.
    static let bodyPhotoPrefix = "fr.seonay.pulse.body-photo."
    /// Pulse's rest end sound (#186), the same one the session screen plays: `Pulse/Sounds`, at the package root.
    static let restEndSoundName = UNNotificationSoundName(PulseSound.restEnd.fileName)

    let now: @Sendable () -> Date

    /// Replaces the previous notification with the same identifier, pending included: a notification scheduled for later
    /// (score without sleep, #199) no longer rings once replaced. With an upcoming `fireDate`, it fires at that moment;
    /// otherwise right away. A system refusal simply leaves the app without a notification.
    func scheduleMorningScore(_ message: MorningScoreMessage, at fireDate: Date?) async {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.today.rawValue]
        var trigger: UNNotificationTrigger?
        if let fireDate, fireDate > now() {
            // An interval, not calendar components: components without a time zone float with the device, so after a time
            // zone change the notification would fire at another instant than the one `DayRefresher` keeps as pending (#291).
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: Self.restEndDelay(until: fireDate, now: now()), repeats: false)
        }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.morningScoreIdentifier])
        await center.addLogged(UNNotificationRequest(identifier: Self.morningScoreIdentifier, content: content, trigger: trigger))
    }

    func cancelMorningScore() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.morningScoreIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.morningScoreIdentifier])
    }

    func cancelAllScheduled() async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    /// Replaces the rest end notification, and removes the one of a previous rest left in the notification center.
    func scheduleRestEnd(at date: Date, message: RestEndMessage) async {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.restTimerIdentifier])
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Self.restEndDelay(until: date, now: now()), repeats: false)
        let request = UNNotificationRequest(identifier: Self.restTimerIdentifier, content: Self.restEndContent(message),
                                            trigger: trigger)
        await center.addLogged(request)
    }

    func cancelRestEnd() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.restTimerIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.restTimerIdentifier])
    }

    /// « Repos terminé » and the next set, Time Sensitive to get past the Sport focus mode (spec M4 §15.2), with the Pulse sound.
    /// Like any notification sound, it is silent in silent mode; the « Son de fin de repos » setting does not turn it off (it only
    /// applies in the app), iOS settings can.
    static func restEndContent(_ message: RestEndMessage) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = UNNotificationSound(named: restEndSoundName)
        content.interruptionLevel = .timeSensitive
        return content
    }

    /// The delay until the rest end; at least one second, the minimum of an interval trigger.
    static func restEndDelay(until date: Date, now: Date) -> TimeInterval {
        max(1, date.timeIntervalSince(now))
    }

    // MARK: - Supplements

    /// The category of supplement reminders, with the « Pris » action: to register at launch.
    static var supplementCategories: Set<UNNotificationCategory> {
        let take = UNNotificationAction(identifier: supplementTakeAction, title: String(localized: "Pris"), options: [],
                                        icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        return [UNNotificationCategory(identifier: supplementCategory, actions: [take], intentIdentifiers: [])]
    }

    /// Removes the pending supplement reminders, then schedules these, at each one's local time.
    func replaceSupplementReminders(with reminders: [SupplementReminder]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.supplementPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let calendar = Calendar.current
        for reminder in reminders {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(identifier: Self.supplementIdentifier(reminder, calendar: calendar),
                                                content: Self.supplementContent(reminder, calendar: calendar),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            await center.addLogged(request)
        }
    }

    /// « fr.seonay.pulse.supplement.<id>.2026-11-20 ».
    static func supplementIdentifier(_ reminder: SupplementReminder, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: reminder.day)
        let day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        return "\(supplementPrefix)\(reminder.supplementID.uuidString).\(day)"
    }

    static func supplementContent(_ reminder: SupplementReminder, calendar: Calendar = .current) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.categoryIdentifier = supplementCategory
        content.userInfo = [
            NotificationRouter.linkKey: AppLink.supplements.rawValue,
            supplementIDKey: reminder.supplementID.uuidString,
            supplementDayKey: reminder.day.timeIntervalSince1970,
            supplementCivilDayKey: ReminderDay.key(for: reminder.day, calendar: calendar)
        ]
        return content
    }

    // MARK: - Bedtime

    /// Removes the pending bedtime reminders, then schedules these, at each one's local time. Just after midnight, the previous
    /// day's one may still be waiting: up to eight at a time.
    func replaceBedtimeReminders(with reminders: [BedtimeReminder]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.bedtimePrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let calendar = Calendar.current
        for reminder in reminders {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(identifier: Self.bedtimeIdentifier(reminder, calendar: calendar),
                                                content: Self.bedtimeContent(reminder),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            await center.addLogged(request)
        }
    }

    /// « fr.seonay.pulse.bedtime.2026-11-20 »: the evening's day, even for a reminder that rings after midnight.
    static func bedtimeIdentifier(_ reminder: BedtimeReminder, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: reminder.evening)
        let day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        return "\(bedtimePrefix)\(day)"
    }

    /// No category or button: tapped, it opens the Night screen.
    static func bedtimeContent(_ reminder: BedtimeReminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.night.rawValue]
        return content
    }

    // MARK: - Forgotten run

    /// Replaces the pending reminder, and removes the one of a previous postponement left in the notification center.
    func scheduleForgotten(at date: Date) async {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.runForgottenIdentifier])
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Self.restEndDelay(until: date, now: now()), repeats: false)
        let request = UNNotificationRequest(identifier: Self.runForgottenIdentifier, content: Self.runForgottenContent(),
                                            trigger: trigger)
        await center.addLogged(request)
    }

    func cancelForgotten() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.runForgottenIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.runForgottenIdentifier])
    }

    /// « Course toujours en cours ? », after 30 min without movement outside a pause.
    static func runForgottenContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Course toujours en cours ?")
        content.body = String(localized: "Aucun déplacement depuis 30 minutes. Ouvre Pulse pour la terminer.")
        content.sound = .default
        return content
    }

    // MARK: - Body photos

    /// Removes the pending body photo reminders and the ones already received, then schedules one at each date, at local time.
    func replaceBodyPhotoReminders(at dates: [Date]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.bodyPhotoPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(Self.bodyPhotoPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
        let calendar = Calendar.current
        for (index, date) in dates.enumerated() {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let request = UNNotificationRequest(identifier: "\(Self.bodyPhotoPrefix)\(index)", content: Self.bodyPhotoContent(),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            await center.addLogged(request)
        }
    }

    func pendingBodyPhotoReminderCount() async -> Int {
        await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.bodyPhotoPrefix) }
            .count
    }

    /// Neutral on the Lock Screen: no image, no word saying which photos it is about. Tapped, it opens the body photos behind Face ID.
    static func bodyPhotoContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "C'est le moment de ta photo de suivi")
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.bodyPhotos.rawValue]
        return content
    }
}
