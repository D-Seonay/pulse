import PulseDomain
import PulseServices
import UserNotifications

/// Asks the system for notification authorization: alert, sound and badge. An error counts as a refusal.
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

    /// Pulse's notification authorization in iOS settings (Settings → Notifications); provisional and ephemeral count as authorized.
    static func status() async -> NotificationAuthorizationStatus {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .denied
        }
    }
}
