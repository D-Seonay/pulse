import Foundation
import PulseWatchLink
import UserNotifications

/// Le délégué du centre de notifications de la montre (spec V2c §5.4) : la notification de fin de repos de l'iPhone reste
/// planifiée, filet de sécurité si l'app montre est fermée ou a planté. Quand la montre suit la séance, elle vibre elle-même à la
/// fin du repos : la notification relayée n'est pas présentée, pour éviter une double vibration. Le comportement réel est à
/// vérifier sur appareil (§12) ; à défaut, la double vibration est acceptée.
final class RestNotificationFilter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    /// Miroir de `UserNotificationScheduler.restTimerIdentifier` de l'iPhone : un seul identifiant pour tous les repos.
    static let restTimerIdentifier = "fr.seonay.pulse.rest-timer"

    private let isFollowingSession: @MainActor @Sendable () -> Bool

    /// `isFollowingSession` : vrai quand la montre affiche une séance en cours, et vibre donc à la fin de son repos.
    init(isFollowingSession: @escaping @MainActor @Sendable () -> Bool) {
        self.isFollowingSession = isFollowingSession
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let isRestEnd = notification.request.identifier == Self.restTimerIdentifier
        if isRestEnd, await isFollowingSession() { return [] }
        return [.banner, .list, .sound]
    }
}
