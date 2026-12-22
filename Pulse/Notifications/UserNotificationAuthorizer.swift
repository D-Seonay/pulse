import PulseDomain
import PulseServices
import UserNotifications

/// Demande l'autorisation des notifications au système : alerte, son et pastille. Une erreur vaut un refus.
struct UserNotificationAuthorizer: NotificationAuthorizing {
    /// Anonymous usage statistics: the answer to the system prompt, only when iOS actually asked (docs/analytics.md).
    var analytics: any AnalyticsTracking = NoAnalytics()

    func requestAuthorization() async -> Bool {
        let prompts = await Self.status() == .notDetermined
        let granted: Bool
        do {
            granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            granted = false
        }
        if prompts { analytics.track(.notificationPermission(granted: granted)) }
        return granted
    }

    /// L'autorisation des notifications de Pulse dans les réglages d'iOS (Paramètres → Notifications) ; provisoire et
    /// éphémère valent une autorisation.
    static func status() async -> NotificationAuthorizationStatus {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .denied
        }
    }
}
