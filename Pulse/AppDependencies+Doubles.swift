import Foundation
import PulseDomain
import PulseServices

// MARK: - Doublures des tests d'interface

extension AppDependencies.Wiring {
    #if DEBUG
    /// Les modes des tests d'interface (mémoire, disque) n'écrivent ni dans les préférences, ni dans le groupe d'apps, ni dans
    /// les notifications, ni dans le dossier des photos de corps de l'app réelle. L'écran en direct y a l'autorisation ;
    /// l'onboarding garde le refus.
    mutating func useMemoryDoubles(defaultsSuite suite: String) {
        defaultsSuite = suite
        notifications = StubNotificationAuthorizer(granted: false)
        liveSessionNotifications = StubNotificationAuthorizer(granted: true)
        widgets = StubWidgetPublisher()
        morningScore = StubNotificationScheduler()
        restNotifier = StubRestTimerNotifier()
        supplementReminders = StubSupplementReminderScheduler()
        bedtimeReminders = StubBedtimeReminderScheduler()
        bodyPhotoReminders = StubBodyPhotoReminderScheduler()
        sessionActivity = StubSessionActivityController()
        run = .stubs
        bodyPhotos = InMemoryBodyPhotoStore()
        healthWriter = nil
        supplementHealth = nil
        healthEraser = StubHealthEraser()
        notificationCanceling = nil
        notificationStatus = { .authorized }
        backgroundDelivery = nil
        analytics = NoAnalytics()
    }
    #endif
}
