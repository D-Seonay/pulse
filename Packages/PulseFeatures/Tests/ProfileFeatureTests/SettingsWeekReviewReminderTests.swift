import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Testing

/// Le rappel du bilan de la semaine dans les notifications des Paramètres.
extension SettingsModelTests {
    @Test func weekReviewReminderIsReadAndChanged() async throws {
        _ = try await storeProfile()
        let store = InMemoryWeekReviewReminderStore()
        let scheduler = StubWeekReviewReminderScheduler()
        var environment = environment()
        environment.weekReviewReminders = WeekReviewReminders(store: store, scheduler: scheduler,
                                                              notifications: StubNotificationAuthorizer(granted: true))
        let model = SettingsModel(environment: environment) { _ in }
        await model.load()
        #expect(model.weekReviewReminder == WeekReviewReminderSettings())

        await model.setWeekReviewReminderMinutes(20 * 60)
        #expect(model.weekReviewReminder?.minutes == 20 * 60 && store.settings.minutes == 20 * 60)
        #expect(await scheduler.reminder?.hour == 20)
        await model.setWeekReviewReminderEnabled(false)
        #expect(model.weekReviewReminder == WeekReviewReminderSettings(enabled: false, minutes: 20 * 60))
        #expect(await scheduler.reminder == nil)
        #expect(await scheduler.replaceCount == 2)
    }

    @Test func withoutServiceThereIsNoWeekReviewRow() async throws {
        _ = try await storeProfile()
        let model = SettingsModel(environment: environment()) { _ in }
        await model.load()
        #expect(model.weekReviewReminder == nil)
    }

    @Test func weekReviewTimesKeepTheStoredOne() {
        #expect(WeekReviewReminderRows.choices(including: 19 * 60) == WeekReviewReminderSettings.choices)
        let odd = WeekReviewReminderRows.choices(including: 9 * 60)
        #expect(odd.first == 9 * 60 && odd.count == WeekReviewReminderSettings.choices.count + 1)
    }
}
