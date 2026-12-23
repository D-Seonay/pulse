import Foundation
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

// MARK: - Supplements, bedtime and settings

extension AppDependencies {
    /// The supplements repository and their service, with the reminders and the Apple Health write from the wiring. The service
    /// reads the profile, the program and the dated week of the day's pass, the sessions without duplicates, the nights of the
    /// local Apple Health cache for the « au coucher » supplements that follow them (setting kept in the preferences suite
    /// that the deletion clears), and the weigh-ins for weight-based doses (#182).
    static func makeSupplements(_ wiring: Wiring, container: ModelContainer, stores: RefresherStores,
                                workouts: any WorkoutRepository) -> (SwiftDataSupplementRepository, SupplementService) {
        let supplements = SwiftDataSupplementRepository(modelContainer: container)
        let service = SupplementService(
            supplements: supplements, programs: stores.programs, profiles: stores.profiles, workouts: workouts,
            reminders: wiring.supplementReminders, health: wiring.supplementHealth, scheduledDays: stores.scheduledDays,
            bedtime: HabitualBedtimeReader(cache: stores.healthCache, calendar: wiring.calendar),
            bedtimeStore: UserDefaultsSupplementBedtimeStore(suiteName: wiring.defaultsSuite),
            measurements: stores.bodyMeasurements, calendar: wiring.calendar, now: wiring.now)
        return (supplements, service)
    }

    /// The profile settings, and the bedtime reminders they reschedule. Supplement reminders, bedtime ones, the
    /// mood and the widgets' appearance depend on a saved setting: the morning score, the end of rest and the engine
    /// reread the profile each time. The bedtime reminders service reads the profile, the program and the dated week of the
    /// day's pass, and the nights from the local Apple Health cache, with the wiring's scheduler.
    static func makeSettings(_ wiring: Wiring, stores: RefresherStores,
                             supplementService: SupplementService) -> (SettingsService, BedtimeReminderService) {
        let bedtime = BedtimeReminderService(
            profiles: stores.profiles, programs: stores.programs, scheduledDays: stores.scheduledDays,
            bedtime: HabitualBedtimeReader(cache: stores.healthCache, calendar: wiring.calendar),
            reminders: wiring.bedtimeReminders, calendar: wiring.calendar, now: wiring.now)
        let widgets = wiring.widgets
        let settings = SettingsService(profiles: stores.profiles, now: wiring.now) { old, new in
            if old.theme != new.theme { await widgets.publishTheme(new.theme) }
            if old.appearance != new.appearance { await widgets.publishAppearance(new.appearance) }
            if old.supplementRemindersEnabled != new.supplementRemindersEnabled { await supplementService.rescheduleReminders() }
            if SleepPlan.settingsChanged(from: old, to: new) { await bedtime.reschedule() }
        }
        return (settings, bedtime)
    }
}
