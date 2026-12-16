import Foundation
import PulseDomain
import PulseServices
import UserNotifications

/// La notification du score du matin, envoyée tout de suite, celle de la fin du repos, les rappels de compléments, ceux du
/// coucher, celui d'une course oubliée, celui des photos de corps, et la suppression des notifications de Pulse. Le rappel de
/// check-in et celui du bilan de la semaine sont dans leurs extensions.
struct UserNotificationScheduler: NotificationScheduling, NotificationCanceling, RestTimerNotifying, SupplementReminderScheduling,
    BedtimeReminderScheduling, RunReminderScheduling, BodyPhotoReminderScheduling {
    static let morningScoreIdentifier = "fr.seonay.pulse.morning-score"
    /// Un seul identifiant : chaque nouveau repos remplace la notification du précédent.
    static let restTimerIdentifier = "fr.seonay.pulse.rest-timer"
    /// Le début de l'identifiant d'un rappel de complément, suivi de l'identifiant du complément et du jour.
    static let supplementPrefix = "fr.seonay.pulse.supplement."
    static let supplementCategory = "fr.seonay.pulse.supplement"
    /// L'action « Pris », qui enregistre la prise sans ouvrir l'app.
    static let supplementTakeAction = "fr.seonay.pulse.supplement.take"
    static let supplementIDKey = "supplementID"
    static let supplementDayKey = "day"
    /// Le jour civil du rappel, « 2026-11-20 » (#216) : `supplementDayKey`, un instant absolu, change de jour avec le fuseau.
    /// Il reste écrit pour une version d'avant qui relirait la notification.
    static let supplementCivilDayKey = "civilDay"
    /// Le début de l'identifiant d'un rappel de coucher, suivi du jour du soir concerné.
    static let bedtimePrefix = "fr.seonay.pulse.bedtime."
    /// Un seul identifiant : chaque report du rappel remplace le précédent.
    static let runForgottenIdentifier = "fr.seonay.pulse.run-forgotten"
    /// Le début de l'identifiant d'un rappel de photos de corps, suivi de son rang.
    static let bodyPhotoPrefix = "fr.seonay.pulse.body-photo."
    /// Le son de fin de repos de Pulse (#186), le même que joue l'écran de séance : `Pulse/Sounds`, à la racine du paquet.
    static let restEndSoundName = UNNotificationSoundName(PulseSound.restEnd.fileName)

    let now: @Sendable () -> Date

    /// Remplace la notification précédente du même identifiant, en attente comprise : une notification planifiée pour plus tard
    /// (score sans sommeil, #199) ne sonne plus une fois remplacée. Avec `fireDate` à venir, elle part à cet instant ;
    /// sinon tout de suite. Un refus du système laisse simplement l'app sans notification.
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

    /// Remplace la notification de fin de repos, et retire celle d'un repos précédent restée dans le centre de notifications.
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

    /// « Repos terminé » et la série suivante, en Time Sensitive pour passer le mode de concentration Sport (spec M4 §15.2), avec
    /// le son Pulse. Comme tout son de notification, il se tait en mode silencieux ; le réglage « Son de fin de repos » ne le
    /// coupe pas (il ne vaut que dans l'app), les réglages d'iOS le peuvent.
    static func restEndContent(_ message: RestEndMessage) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = UNNotificationSound(named: restEndSoundName)
        content.interruptionLevel = .timeSensitive
        return content
    }

    /// Le délai jusqu'à la fin du repos ; au moins une seconde, le minimum d'un déclencheur à intervalle.
    static func restEndDelay(until date: Date, now: Date) -> TimeInterval {
        max(1, date.timeIntervalSince(now))
    }

    // MARK: - Compléments

    /// La catégorie des rappels de compléments, avec l'action « Pris » : à enregistrer au lancement.
    static var supplementCategories: Set<UNNotificationCategory> {
        let take = UNNotificationAction(identifier: supplementTakeAction, title: String(localized: "Pris"), options: [],
                                        icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        return [UNNotificationCategory(identifier: supplementCategory, actions: [take], intentIdentifiers: [])]
    }

    /// Retire les rappels de compléments en attente, puis planifie ceux-ci, à l'heure locale de chacun.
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

    // MARK: - Coucher

    /// Retire les rappels de coucher en attente, puis planifie ceux-ci, à l'heure locale de chacun. Juste après minuit, celui de
    /// la veille peut encore attendre : jusqu'à huit à la fois.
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

    /// « fr.seonay.pulse.bedtime.2026-11-20 » : le jour du soir, même pour un rappel qui sonne après minuit.
    static func bedtimeIdentifier(_ reminder: BedtimeReminder, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: reminder.evening)
        let day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        return "\(bedtimePrefix)\(day)"
    }

    /// Sans catégorie ni bouton : touché, il ouvre l'écran Nuit.
    static func bedtimeContent(_ reminder: BedtimeReminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.night.rawValue]
        return content
    }

    // MARK: - Course oubliée

    /// Remplace le rappel en attente, et retire celui d'un report précédent resté dans le centre de notifications.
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

    /// « Course toujours en cours ? », après 30 min sans déplacement hors pause.
    static func runForgottenContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Course toujours en cours ?")
        content.body = String(localized: "Aucun déplacement depuis 30 minutes. Ouvre Pulse pour la terminer.")
        content.sound = .default
        return content
    }

    // MARK: - Photos de corps

    /// Retire les rappels de photos de corps en attente et ceux déjà reçus, puis en planifie un à chaque date, à l'heure locale.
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

    /// Neutre sur l'écran verrouillé : ni image, ni mot qui dise de quelles photos il s'agit. Touchée, elle ouvre les photos de
    /// corps derrière Face ID.
    static func bodyPhotoContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "C'est le moment de ta photo de suivi")
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.bodyPhotos.rawValue]
        return content
    }
}
