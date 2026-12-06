import Foundation
import os
import PulseDomain
import PulseServices
import UserNotifications

/// Le délégué du centre de notifications : une notification touchée ouvre l'onglet de son lien ; l'app ouverte affiche les autres,
/// mais tait le score du matin, déjà à l'écran (le passage au premier plan le retire du centre de notifications), la fin du
/// repos quand l'écran de séance la voit et l'annonce déjà (vibration longue et son, spec M4 §15.2, #186), et le rappel de
/// check-in, que la bannière de l'accueil demande déjà. L'action « Pris » d'un rappel de complément enregistre la prise sans
/// ouvrir l'app (spec M5 §7), comme une réponse rapide du rappel de check-in enregistre le check-in.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    /// La clé du lien dans `userInfo`, posée par `UserNotificationScheduler`.
    static let linkKey = "link"

    private let router: AppRouter
    private let supplements: SupplementService
    private let checkIns: CheckInReminderService?
    /// Vrai quand l'écran de séance voit le repos finir en direct (`LiveSessionCoordinator.isWatchingRestEnd`).
    private let sessionWatchesRestEnd: @MainActor @Sendable () -> Bool

    init(router: AppRouter, supplements: SupplementService, checkIns: CheckInReminderService? = nil,
         sessionWatchesRestEnd: @escaping @MainActor @Sendable () -> Bool = { false }) {
        self.router = router
        self.supplements = supplements
        self.checkIns = checkIns
        self.sessionWatchesRestEnd = sessionWatchesRestEnd
    }

    /// Le jour d'un rappel de check-in ; `nil` pour une autre notification. Le jour civil écrit dans le rappel est relu dans
    /// le fuseau du moment (#216) : touché après un voyage, le rappel du 20 reste celui du 20.
    static func checkInDay(from userInfo: [AnyHashable: Any], calendar: Calendar = .current) -> Date? {
        ReminderDay.day(key: userInfo[UserNotificationScheduler.checkInCivilDayKey],
                        legacyTimestamp: userInfo[UserNotificationScheduler.checkInDayKey], calendar: calendar)
    }

    /// Le complément et le jour d'un rappel ; `nil` pour une autre notification. Le jour se relit comme celui du check-in.
    static func supplementIntake(from userInfo: [AnyHashable: Any], calendar: Calendar = .current) -> (id: UUID, day: Date)? {
        guard let id = (userInfo[UserNotificationScheduler.supplementIDKey] as? String).flatMap(UUID.init(uuidString:)),
              let day = ReminderDay.day(key: userInfo[UserNotificationScheduler.supplementCivilDayKey],
                                        legacyTimestamp: userInfo[UserNotificationScheduler.supplementDayKey],
                                        calendar: calendar) else { return nil }
        return (id, day)
    }

    /// Le lien de la notification ; « Aujourd'hui » quand il manque ou est inconnu.
    static func link(from userInfo: [AnyHashable: Any]) -> AppLink {
        (userInfo[linkKey] as? String).flatMap(AppLink.init(rawValue:)) ?? .today
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        if response.actionIdentifier == UserNotificationScheduler.supplementTakeAction,
           let intake = Self.supplementIntake(from: userInfo) {
            // Une prise déjà cochée, ou un complément supprimé entre-temps, ne compte pas : rien d'autre à faire.
            do {
                _ = try await supplements.take(supplementID: intake.id, day: intake.day)
            } catch {
                logger.failure("Prise de complément depuis la notification non enregistrée", error)
            }
            await router.supplementsChanged()
            return
        }
        if let answer = UserNotificationScheduler.checkInAnswer(fromAction: response.actionIdentifier),
           let day = Self.checkInDay(from: userInfo) {
            // Une réponse d'arrière-plan ne peut pas ouvrir l'app : un check-in refusé (la notification de la veille touchée après
            // minuit, un score mesuré déjà là) n'est signalé nulle part, et l'accueil redemande le check-in du jour à l'ouverture.
            if await checkIns?.answer(answer, day: day) == false {
                logger.notice("Réponse rapide de check-in non enregistrée (autre jour ou check-in refusé)")
            }
            return
        }
        await router.open(Self.link(from: userInfo))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let identifier = notification.request.identifier
        let watched = identifier == UserNotificationScheduler.restTimerIdentifier ? await sessionWatchesRestEnd() : false
        return Self.presentationOptions(forIdentifier: identifier, sessionWatchesRestEnd: watched)
    }

    /// Rien pour le score du matin et le rappel de check-in, ni pour la fin du repos quand l'écran de séance la voit (il joue
    /// le même son, il n'en faut pas deux) ; une bannière et un son pour le reste, dont la fin du repos vue d'un autre onglet ou
    /// derrière un écran plein (le son Pulse de la notification, qui respecte le mode silencieux).
    static func presentationOptions(forIdentifier identifier: String,
                                    sessionWatchesRestEnd: Bool = false) -> UNNotificationPresentationOptions {
        if identifier == UserNotificationScheduler.restTimerIdentifier {
            return sessionWatchesRestEnd ? [] : [.banner, .sound]
        }
        return identifier == UserNotificationScheduler.morningScoreIdentifier
            || identifier.hasPrefix(UserNotificationScheduler.checkInPrefix) ? [] : [.banner, .sound]
    }
}
