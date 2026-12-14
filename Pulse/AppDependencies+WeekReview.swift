import Foundation
import PulseDomain
import PulseServices

// MARK: - Bilan de la semaine

extension AppDependencies {
    /// Le rappel du dimanche : son réglage dans la suite de préférences que la suppression vide, l'autorisation des notifications
    /// de l'app. Il est planifié par le planificateur des rappels du coucher quand celui-ci sait le faire (l'app réelle), par une
    /// doublure sinon (tests, modes des tests d'interface), comme le rappel de check-in.
    static func weekReviewReminders(_ wiring: Wiring) -> WeekReviewReminders {
        WeekReviewReminders(
            store: UserDefaultsWeekReviewReminderStore(suiteName: wiring.defaultsSuite),
            scheduler: (wiring.bedtimeReminders as? any WeekReviewReminderScheduling) ?? StubWeekReviewReminderScheduler(),
            notifications: wiring.notifications)
    }

    /// Les bilans de la semaine ne gardent rien (ils relisent les dépôts à chaque lecture) : les mêmes dépôts que les Stats, la
    /// semaine datée du Planning et les autres entraînements d'Apple Santé pour la décharge proposée.
    var weekReviews: WeekReviewService {
        WeekReviewService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduledDays,
                          recoveries: recovery, userExercises: userExercises, library: content, calendar: calendar, now: now,
                          runEfforts: run.bestEfforts, activities: healthActivities)
    }
}
