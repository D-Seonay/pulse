import Foundation
import os
import PulseDomain
import PulseServices
import UserNotifications

/// The notification center delegate: a tapped notification opens its link's tab; the open app shows the others, but silences the
/// morning score, already on screen (moving to the foreground removes it from the notification center), the rest end when the
/// session screen sees it and already announces it (long vibration and sound, spec M4 §15.2, #186), and the check-in reminder,
/// which the Today banner already asks for. The « Pris » action of a supplement reminder records the intake without opening
/// the app (spec M5 §7), as a quick answer to the check-in reminder records the check-in.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    /// The key of the link in `userInfo`, set by `UserNotificationScheduler`.
    static let linkKey = "link"

    private let router: AppRouter
    private let supplements: SupplementService
    private let checkIns: CheckInReminderService?
    /// True when the session screen sees the rest end live (`LiveSessionCoordinator.isWatchingRestEnd`).
    private let sessionWatchesRestEnd: @MainActor @Sendable () -> Bool
    /// True when the store did not open: the services then write to an in-memory fallback store (#216).
    private let storageUnavailable: Bool
    /// Says the refusal of a background action: a notification, the only way without opening the app.
    private let announceRefusal: @Sendable (StorageUnavailableText.Refusal) async -> Void

    init(router: AppRouter, supplements: SupplementService, checkIns: CheckInReminderService? = nil,
         storageUnavailable: Bool = false,
         announceRefusal: @escaping @Sendable (StorageUnavailableText.Refusal) async -> Void = NotificationRouter.postRefusal,
         sessionWatchesRestEnd: @escaping @MainActor @Sendable () -> Bool = { false }) {
        self.router = router
        self.supplements = supplements
        self.checkIns = checkIns
        self.storageUnavailable = storageUnavailable
        self.announceRefusal = announceRefusal
        self.sessionWatchesRestEnd = sessionWatchesRestEnd
    }

    /// The identifier of a refusal notification: only one, the last refusal replaces the previous one.
    static let storageRefusalIdentifier = "fr.seonay.pulse.storage-unavailable"

    /// The write that a notification action would do without opening the app, refused when the store did not open: « Pris » would not
    /// find the supplement in the empty fallback store, and the intake would be lost without a word; the check-in answer would be
    /// written there, lost at relaunch. `nil` when the store is open, or for an action that writes nothing.
    static func refusedWrite(action: String, userInfo: [AnyHashable: Any],
                             storageUnavailable: Bool) -> StorageUnavailableText.Refusal? {
        guard storageUnavailable else { return nil }
        if action == UserNotificationScheduler.supplementTakeAction, supplementIntake(from: userInfo) != nil {
            return .supplementIntake
        }
        if UserNotificationScheduler.checkInAnswer(fromAction: action) != nil, checkInDay(from: userInfo) != nil {
            return .checkIn
        }
        return nil
    }

    /// A refusal's notification, immediate: tapping it opens the app, which shows the « stockage indisponible » screen.
    static func refusalRequest(_ refusal: StorageUnavailableText.Refusal) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = StorageUnavailableText.noticeTitle(refusal)
        content.body = StorageUnavailableText.noticeBody
        content.sound = .default
        content.userInfo = [linkKey: AppLink.today.rawValue]
        return UNNotificationRequest(identifier: storageRefusalIdentifier, content: content, trigger: nil)
    }

    static let postRefusal: @Sendable (StorageUnavailableText.Refusal) async -> Void = { refusal in
        await UNUserNotificationCenter.current().addLogged(refusalRequest(refusal))
    }

    /// The day of a check-in reminder; `nil` for another notification. The civil day written in the reminder is reread in the time zone
    /// of the moment (#216): tapped after a trip, the reminder of the 20th stays that of the 20th.
    static func checkInDay(from userInfo: [AnyHashable: Any], calendar: Calendar = .current) -> Date? {
        ReminderDay.day(key: userInfo[UserNotificationScheduler.checkInCivilDayKey],
                        legacyTimestamp: userInfo[UserNotificationScheduler.checkInDayKey], calendar: calendar)
    }

    /// The supplement and the day of a reminder; `nil` for another notification. The day is reread like the check-in one.
    static func supplementIntake(from userInfo: [AnyHashable: Any], calendar: Calendar = .current) -> (id: UUID, day: Date)? {
        guard let id = (userInfo[UserNotificationScheduler.supplementIDKey] as? String).flatMap(UUID.init(uuidString:)),
              let day = ReminderDay.day(key: userInfo[UserNotificationScheduler.supplementCivilDayKey],
                                        legacyTimestamp: userInfo[UserNotificationScheduler.supplementDayKey],
                                        calendar: calendar) else { return nil }
        return (id, day)
    }

    /// The notification's link; « Aujourd'hui » when it is missing or unknown.
    static func link(from userInfo: [AnyHashable: Any]) -> AppLink {
        (userInfo[linkKey] as? String).flatMap(AppLink.init(rawValue:)) ?? .today
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        if let refusal = Self.refusedWrite(action: response.actionIdentifier, userInfo: userInfo,
                                           storageUnavailable: storageUnavailable) {
            logger.notice("Action de notification refusée : le magasin ne s'est pas ouvert")
            await announceRefusal(refusal)
            return
        }
        if response.actionIdentifier == UserNotificationScheduler.supplementTakeAction,
           let intake = Self.supplementIntake(from: userInfo) {
            // An intake already checked, or a supplement deleted in the meantime, does not count: nothing else to do.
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
            // A background answer cannot open the app: a refused check-in (yesterday's notification tapped after midnight,
            // a measured score already there) is reported nowhere, and Today asks for the day's check-in again on opening.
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

    /// Nothing for the morning score and the check-in reminder, nor for the rest end when the session screen sees it (it plays the
    /// same sound, two are not needed); a banner and a sound for the rest, including the rest end seen from another tab or behind a
    /// full-screen view (the Pulse notification sound, which respects silent mode).
    static func presentationOptions(forIdentifier identifier: String,
                                    sessionWatchesRestEnd: Bool = false) -> UNNotificationPresentationOptions {
        if identifier == UserNotificationScheduler.restTimerIdentifier {
            return sessionWatchesRestEnd ? [] : [.banner, .sound]
        }
        return identifier == UserNotificationScheduler.morningScoreIdentifier
            || identifier.hasPrefix(UserNotificationScheduler.checkInPrefix) ? [] : [.banner, .sound]
    }
}
