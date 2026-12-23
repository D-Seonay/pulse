import Foundation
import PulseDomain
import PulseServices

// MARK: - Rappel de check-in

extension AppDependencies {
    /// The check-in reminder: its setting in the preferences suite that deletion clears, the profile, the check-ins and
    /// scores, the watch measurements and the nights from the local Apple Health cache. It is scheduled by the bedtime
    /// reminders scheduler when it can do so (the real app), by a fake otherwise (tests, UI test modes). A quick answer
    /// goes through the day's pass, like the Today tab check-in.
    static func checkIns(_ wiring: Wiring, _ stores: RefresherStores, _ refresher: DayRefresher) -> CheckInReminderService {
        CheckInReminderService(
            store: UserDefaultsCheckInReminderStore(suiteName: wiring.defaultsSuite), profiles: stores.profiles,
            recovery: stores.recovery, cache: stores.healthCache,
            scheduler: (wiring.bedtimeReminders as? any CheckInReminderScheduling) ?? StubCheckInReminderScheduler(),
            notifications: wiring.notifications, saveCheckIn: { _ = try await refresher.saveCheckIn($0) },
            calendar: wiring.calendar, now: wiring.now)
    }
}
