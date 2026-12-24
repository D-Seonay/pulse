import Foundation
import PulseDomain
import PulseServices

// MARK: - Doublures des tests d'interface

extension AppDependencies.Wiring {
    #if DEBUG
    /// The UI test modes (memory, disk) write neither to preferences, nor to the app group, nor to notifications, nor to
    /// the real app's body photos folder. The live screen is authorized there; onboarding keeps the denial.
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
