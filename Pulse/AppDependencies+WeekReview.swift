import Foundation
import PulseDomain
import PulseServices

// MARK: - Week review

extension AppDependencies {
    /// The Sunday reminder: its setting in the preferences suite that full deletion empties, the app's notification authorization.
    /// It is scheduled by the bedtime reminder scheduler when it can do so (the real app), by a fake otherwise (tests, UI test modes),
    /// like the check-in reminder.
    static func weekReviewReminders(_ wiring: Wiring) -> WeekReviewReminders {
        WeekReviewReminders(
            store: UserDefaultsWeekReviewReminderStore(suiteName: wiring.defaultsSuite),
            scheduler: (wiring.bedtimeReminders as? any WeekReviewReminderScheduling) ?? StubWeekReviewReminderScheduler(),
            notifications: wiring.notifications)
    }

    /// The week reviews keep nothing (they reread the repositories on each read): the same repositories as Stats, the dated Planning
    /// week and the other Apple Health workouts for the proposed deload.
    var weekReviews: WeekReviewService {
        WeekReviewService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduledDays,
                          recoveries: recovery, userExercises: userExercises, library: content, calendar: calendar, now: now,
                          runEfforts: run.bestEfforts, activities: healthActivities)
    }
}
