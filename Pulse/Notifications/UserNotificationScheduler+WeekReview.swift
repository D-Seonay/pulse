import Foundation
import PulseDomain
import UserNotifications

// MARK: - Bilan de la semaine

/// Le rappel du bilan de la semaine : une notification répétée chaque dimanche à l'heure choisie, au texte générique ; touchée,
/// elle ouvre le bilan de la semaine qui se termine.
extension UserNotificationScheduler: WeekReviewReminderScheduling {
    /// Un seul identifiant : le rappel replanifié remplace le précédent.
    static let weekReviewIdentifier = "fr.seonay.pulse.week-review"

    /// Retire le rappel en attente, puis planifie celui-ci, répété chaque semaine à l'heure locale ; `nil` le retire seulement.
    func replaceWeekReviewReminder(with reminder: WeekReviewReminder?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.weekReviewIdentifier])
        guard let reminder else { return }
        let request = UNNotificationRequest(identifier: Self.weekReviewIdentifier, content: Self.weekReviewContent(reminder),
                                            trigger: Self.weekReviewTrigger(reminder))
        await center.addLogged(request)
    }

    /// Le jour de la semaine et l'heure, sans date : le déclencheur revient chaque semaine.
    static func weekReviewTrigger(_ reminder: WeekReviewReminder) -> UNCalendarNotificationTrigger {
        var components = DateComponents()
        components.weekday = reminder.weekday
        components.hour = reminder.hour
        components.minute = reminder.minute
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
    }

    /// Sans catégorie ni bouton : touché, il ouvre le bilan.
    static func weekReviewContent(_ reminder: WeekReviewReminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = [NotificationRouter.linkKey: AppLink.weekReview.rawValue]
        return content
    }
}
