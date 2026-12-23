import PulseDomain
import UserNotifications

extension UNUserNotificationCenter {
    /// `add` that logs: a refused request (authorization withdrawn, notification cap) does nothing else, as before.
    func addLogged(_ request: UNNotificationRequest) async {
        do {
            try await add(request)
        } catch {
            logger.failure("Notification non programmée", error)
        }
    }
}
