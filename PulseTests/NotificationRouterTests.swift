import Foundation
@testable import Pulse
import PulseDomain
import PulseServices
import Testing
import UserNotifications

@Suite struct NotificationRouterTests {
    /// The session screen sees the end of rest and plays the sound: the notification stays quiet, no double sound.
    @Test func restEndStaysSilentWhileTheSessionScreenWatchesIt() {
        #expect(UserNotificationScheduler.restTimerIdentifier == "fr.seonay.pulse.rest-timer")
        #expect(NotificationRouter.presentationOptions(forIdentifier: UserNotificationScheduler.restTimerIdentifier,
                                                       sessionWatchesRestEnd: true).isEmpty)
    }

    /// App open on another tab, or session covered (#186): the notification sounds, with the Pulse sound.
    @Test func restEndSoundsWhenTheSessionScreenDoesNotWatchIt() {
        #expect(NotificationRouter.presentationOptions(forIdentifier: UserNotificationScheduler.restTimerIdentifier,
                                                       sessionWatchesRestEnd: false) == [.banner, .sound])
        // The other notifications do not depend on the session screen.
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

    /// The Pulse sound, the same as in the app, not the system sound (#186); the file is at the root of the app bundle, the
    /// only place where the notification looks for it.
    @Test func restEndPlaysThePulseSound() {
        let content = UserNotificationScheduler.restEndContent(RestEndMessage(title: "Repos terminé", body: ""))
        #expect(UserNotificationScheduler.restEndSoundName.rawValue == "pulse-rest-end.caf")
        #expect(content.sound == UNNotificationSound(named: UserNotificationScheduler.restEndSoundName))
        #expect(content.sound != UNNotificationSound.default)
        for sound in PulseSound.allCases {
            #expect(Bundle.main.url(forResource: sound.fileName, withExtension: nil) != nil, "\(sound.fileName)")
        }
    }

    // MARK: Bedtime reminder

    private static let paris: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return calendar
    }()

    /// The evening of Friday, November 20, 2026, reminder at 22:15.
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

    // MARK: Storage unavailable (#216)

    /// Store not open: « Pris » and the quick check-in answer are refused; tapping the notification still opens the app.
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
        // Tapping the notification writes nothing: the app opens on the « stockage indisponible » screen.
        #expect(NotificationRouter.refusedWrite(action: UNNotificationDefaultActionIdentifier, userInfo: supplement,
                                                storageUnavailable: true) == nil)
        #expect(NotificationRouter.refusedWrite(action: take, userInfo: [:], storageUnavailable: true) == nil)
    }

    /// The refusal is said by an immediate notification, which opens the app.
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

    /// Siri shortcuts answer with the refusal instead of reading the fallback store.
    @Test func shortcutsRefuseWhenTheStoreDidNotOpen() {
        let failure = StoreFailure(message: "Le stockage n'a pas pu être ouvert", isFromNewerBuild: false)
        let failed = AppDependencies.testing(storeError: failure)
        #expect(failed.isStorageUnavailable && failed.storageRefusal == StorageUnavailableText.shortcutReply)
        #expect(throws: StorageUnavailableError.self) { try failed.requireStorage() }
        let opened = AppDependencies.testing()
        #expect(!opened.isStorageUnavailable && opened.storageRefusal == nil)
        #expect(throws: Never.self) { try opened.requireStorage() }
    }
}
