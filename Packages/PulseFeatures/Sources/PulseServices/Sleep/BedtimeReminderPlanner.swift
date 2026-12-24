import Foundation
import PulseDomain

/// The bedtime reminders to schedule: one per evening, from the day before to D+6, never in the past nor outside 18:00 … 03:00. The
/// previous evening only stays between midnight and 03:00, while its reminder has not rung: scheduling at 00:05 keeps the 00:15
/// reminder. Pure: the times come from the given calendar.
public enum BedtimeReminderPlanner {
    public static let horizonEvenings = 7

    /// `sessionName(jour)`: the name of the session planned that day, `nil` on a rest day. `nightAsleepMinutes(jour)`: the minutes
    /// asleep of the night that ends that morning (local midnight of the wake-up day), `nil` if unknown; an evening only mentions a
    /// short night if it is the one that ended that same morning. `sleepDebtMinutes(jour)`: the debt of the 7 nights ending that
    /// morning (`SleepDebtWindow`), `nil` if that morning's night is unknown. The reminder mentions debt from one hour up, and only
    /// when the nights before add to it: a debt that comes only from last night is better said « nuit courte ».
    public static func reminders(plan: SleepPlan, nightAsleepMinutes: (Date) -> Int?, sleepDebtMinutes: (Date) -> Int? = { _ in nil },
                                 sessionName: (Date) -> String?, now: Date, calendar: Calendar) -> [BedtimeReminder] {
        guard plan.reminderEnabled else { return [] }
        let today = calendar.startOfDay(for: now)
        let planned = (-1..<horizonEvenings).compactMap { offset -> BedtimeReminder? in
            guard let evening = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = plan.reminderDate(onEvening: evening, calendar: calendar), fire > now,
                  let bedtime = plan.bedtime(onEvening: evening, calendar: calendar),
                  let tomorrow = calendar.date(byAdding: .day, value: 1, to: evening),
                  let wake = plan.wakeMinutes(weekend: SleepPlan.wakesOnWeekend(afterEvening: evening, calendar: calendar))
            else { return nil }
            // An incomplete night (under 3 h recorded) counts as an unknown night: neither « nuit courte », nor a gap to the goal.
            let lastNight = nightAsleepMinutes(evening).flatMap { SleepGoal.isIncompleteNight(asleepMinutes: $0) ? nil : $0 }
            let shortNight = lastNight.flatMap { SleepGoal.isShortNight(asleepMinutes: $0, goalMinutes: plan.goalMinutes) ? $0 : nil }
            let lastNightGap = max(0, plan.goalMinutes - (lastNight ?? plan.goalMinutes))
            let debt = sleepDebtMinutes(evening).flatMap {
                $0 >= BedtimeReminderText.debtThresholdMinutes && $0 > lastNightGap ? $0 : nil
            }
            let body = BedtimeReminderText.body(goalMinutes: plan.goalMinutes, wakeMinutes: wake, shortNightMinutes: shortNight,
                                                sessionName: sessionName(tomorrow), debtMinutes: debt)
            return BedtimeReminder(evening: evening, fireDate: fire,
                                   title: BedtimeReminderText.title(bedtime: bedtime, calendar: calendar), body: body)
        }
        return NotificationBudget.soonest(planned, for: .bedtime, fireDate: \.fireDate)
    }
}
