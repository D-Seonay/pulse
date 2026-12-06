import Foundation
@testable import Pulse
import PulseDomain
import PulseServices
import Testing
import UserNotifications

@Suite struct NotificationRouterTests {
    /// L'écran de séance voit la fin du repos et joue le son : la notification se tait, pas de son en double.
    @Test func restEndStaysSilentWhileTheSessionScreenWatchesIt() {
        #expect(UserNotificationScheduler.restTimerIdentifier == "fr.seonay.pulse.rest-timer")
        #expect(NotificationRouter.presentationOptions(forIdentifier: UserNotificationScheduler.restTimerIdentifier,
                                                       sessionWatchesRestEnd: true).isEmpty)
    }

    /// App ouverte sur un autre onglet, ou séance recouverte (#186) : la notification sonne, avec le son Pulse.
    @Test func restEndSoundsWhenTheSessionScreenDoesNotWatchIt() {
        #expect(NotificationRouter.presentationOptions(forIdentifier: UserNotificationScheduler.restTimerIdentifier,
                                                       sessionWatchesRestEnd: false) == [.banner, .sound])
        // Les autres notifications ne dépendent pas de l'écran de séance.
        #expect(NotificationRouter.presentationOptions(forIdentifier: UserNotificationScheduler.morningScoreIdentifier,
                                                       sessionWatchesRestEnd: false).isEmpty)
    }

    @Test func restEndIsTimeSensitive() {
        let content = UserNotificationScheduler.restEndContent(RestEndMessage(title: "Repos terminé",
                                                                              body: "Développé couché, série 3 : 70 kg × 5"))
        #expect(content.interruptionLevel == .timeSensitive)
        #expect(content.title == "Repos terminé")
        #expect(content.body == "Développé couché, série 3 : 70 kg × 5")
    }

    /// Le son Pulse, le même que dans l'app, et pas le son système (#186) ; le fichier est à la racine du paquet de l'app, le
    /// seul endroit où la notification le cherche.
    @Test func restEndPlaysThePulseSound() {
        let content = UserNotificationScheduler.restEndContent(RestEndMessage(title: "Repos terminé", body: ""))
        #expect(UserNotificationScheduler.restEndSoundName.rawValue == "pulse-rest-end.caf")
        #expect(content.sound == UNNotificationSound(named: UserNotificationScheduler.restEndSoundName))
        #expect(content.sound != UNNotificationSound.default)
        for sound in PulseSound.allCases {
            #expect(Bundle.main.url(forResource: sound.fileName, withExtension: nil) != nil, "\(sound.fileName)")
        }
    }

    // MARK: Rappel de coucher

    private static let paris: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return calendar
    }()

    /// Le soir du vendredi 20 novembre 2026, rappel à 22 h 15.
    private static func bedtimeReminder() -> BedtimeReminder {
        let evening = paris.date(from: DateComponents(year: 2026, month: 11, day: 20)) ?? .distantPast
        return BedtimeReminder(evening: evening, fireDate: evening.addingTimeInterval(22 * 3600 + 15 * 60),
                               title: "Couche-toi vers 22:45", body: "Vise 8 h de sommeil.")
    }

    @Test func bedtimeReminderLinksToTheNight() {
        let content = UserNotificationScheduler.bedtimeContent(Self.bedtimeReminder())
        #expect(NotificationRouter.link(from: content.userInfo) == .night)
        #expect(content.title == "Couche-toi vers 22:45")
        #expect(content.body == "Vise 8 h de sommeil.")
        #expect(content.categoryIdentifier.isEmpty)
    }

    @Test func bedtimeIdentifierNamesTheEvening() {
        #expect(UserNotificationScheduler.bedtimeIdentifier(Self.bedtimeReminder(), calendar: Self.paris)
            == "fr.seonay.pulse.bedtime.2026-11-20")
        #expect(UserNotificationScheduler.bedtimePrefix == "fr.seonay.pulse.bedtime.")
    }

    @Test func bedtimeReminderShowsABannerInForeground() {
        let identifier = UserNotificationScheduler.bedtimeIdentifier(Self.bedtimeReminder(), calendar: Self.paris)
        #expect(NotificationRouter.presentationOptions(forIdentifier: identifier) == [.banner, .sound])
    }

    @Test func restEndFiresAtItsEndAndNeverInThePast() {
        let now = Date(timeIntervalSince1970: 1_793_000_000)
        #expect(UserNotificationScheduler.restEndDelay(until: now.addingTimeInterval(90), now: now) == 90)
        #expect(UserNotificationScheduler.restEndDelay(until: now.addingTimeInterval(0.2), now: now) == 1)
        #expect(UserNotificationScheduler.restEndDelay(until: now.addingTimeInterval(-30), now: now) == 1)
    }

    // MARK: Stockage indisponible (#216)

    /// Magasin non ouvert : « Pris » et la réponse rapide au check-in sont refusés ; toucher la notification ouvre encore l'app.
    @Test func backgroundWritesAreRefusedWhenTheStoreDidNotOpen() {
        let supplement: [AnyHashable: Any] = [UserNotificationScheduler.supplementIDKey: UUID().uuidString,
                                              UserNotificationScheduler.supplementCivilDayKey: "2026-11-20"]
        let checkIn: [AnyHashable: Any] = [UserNotificationScheduler.checkInCivilDayKey: "2026-11-20"]
        let take = UserNotificationScheduler.supplementTakeAction
        let answer = UserNotificationScheduler.checkInCategories.flatMap(\.actions).map(\.identifier)
        #expect(NotificationRouter.supplementIntake(from: supplement) != nil && NotificationRouter.checkInDay(from: checkIn) != nil)

        #expect(NotificationRouter.refusedWrite(action: take, userInfo: supplement, storageUnavailable: true) == .supplementIntake)
        #expect(answer.count == 3)
        for identifier in answer {
            #expect(NotificationRouter.refusedWrite(action: identifier, userInfo: checkIn, storageUnavailable: true) == .checkIn)
            #expect(NotificationRouter.refusedWrite(action: identifier, userInfo: checkIn, storageUnavailable: false) == nil)
        }
        #expect(NotificationRouter.refusedWrite(action: take, userInfo: supplement, storageUnavailable: false) == nil)
        // Toucher la notification n'écrit rien : l'app s'ouvre sur l'écran « stockage indisponible ».
        #expect(NotificationRouter.refusedWrite(action: UNNotificationDefaultActionIdentifier, userInfo: supplement,
                                                storageUnavailable: true) == nil)
        #expect(NotificationRouter.refusedWrite(action: take, userInfo: [:], storageUnavailable: true) == nil)
    }

    /// Le refus est dit par une notification immédiate, qui ouvre l'app.
    @Test func aRefusalIsSaidByANotification() {
        for refusal in StorageUnavailableText.Refusal.allCases {
            let request = NotificationRouter.refusalRequest(refusal)
            #expect(request.identifier == NotificationRouter.storageRefusalIdentifier && request.trigger == nil)
            #expect(request.content.title == StorageUnavailableText.noticeTitle(refusal))
            #expect(request.content.body == StorageUnavailableText.noticeBody)
            #expect(NotificationRouter.link(from: request.content.userInfo) == .today)
            #expect(NotificationRouter.presentationOptions(forIdentifier: request.identifier) == [.banner, .sound])
        }
    }

    /// Les raccourcis Siri répondent par le refus au lieu de lire le magasin de secours.
    @Test func shortcutsRefuseWhenTheStoreDidNotOpen() {
        let failed = AppDependencies.testing(storeError: "Le stockage n'a pas pu être ouvert")
        #expect(failed.isStorageUnavailable && failed.storageRefusal == StorageUnavailableText.shortcutReply)
        #expect(throws: StorageUnavailableError.self) { try failed.requireStorage() }
        let opened = AppDependencies.testing()
        #expect(!opened.isStorageUnavailable && opened.storageRefusal == nil)
        #expect(throws: Never.self) { try opened.requireStorage() }
    }
}
