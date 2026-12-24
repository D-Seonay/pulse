import Foundation
import PulseDomain

/// The supplement reminders to schedule (spec M5 §7): one one-off notification per supplement and per due day, over the
/// next 14 days, never in the past nor for a supplement already taken that day.
public enum SupplementReminderPlanner {
    public static let horizonDays = 14
    /// iOS keeps 64 pending notifications: supplement reminders take what the other types leave under Pulse's cap
    /// (`NotificationBudget`, #280), the nearest first.
    public static var maximumCount: Int { NotificationBudget.budget(for: .supplements) }
    /// Delay of the « après la séance » reminder, after the actual end of the session.
    public static let afterWorkoutDelayMinutes = 45

    public static func reminders(schedule: SupplementSchedule, now: Date, enabled: Bool) -> [SupplementReminder] {
        guard enabled else { return [] }
        let calendar = schedule.calendar
        let today = calendar.startOfDay(for: now)
        var reminders: [SupplementReminder] = []
        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            for item in schedule.items(on: day) where item.supplement.reminderEnabled && !item.isTaken {
                guard let fire = fireDate(of: item, on: day, schedule: schedule), fire > now else { continue }
                reminders.append(SupplementReminder(supplementID: item.supplement.id, day: day, fireDate: fire,
                                                    title: item.supplement.name,
                                                    body: SupplementText.reminderBody(item.supplement)))
            }
        }
        return NotificationBudget.soonest(reminders, for: .supplements, fireDate: \.fireDate)
    }

    /// The reminder time; `nil` for « avant la séance » on a rest day, and for « après la séance » until it is finished.
    static func fireDate(of item: SupplementDueItem, on day: Date, schedule: SupplementSchedule) -> Date? {
        let calendar = schedule.calendar
        switch item.supplement.timing {
        case .fixedTime, .bedtime:
            return calendar.date(byAdding: .minute, value: item.plannedMinutes, to: day)
        case .beforeWorkout:
            guard schedule.isTrainingDay(day) else { return nil }
            return calendar.date(byAdding: .minute, value: item.plannedMinutes, to: day)
        case .afterWorkout:
            guard let end = schedule.workoutEnd(on: day) else { return nil }
            return calendar.date(byAdding: .minute, value: afterWorkoutDelayMinutes, to: end)
        }
    }
}
