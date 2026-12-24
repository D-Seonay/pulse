import Foundation
import PulseDomain

/// The recommended bedtime: the target wake time, minus the sleep goal, minus 15 minutes to fall asleep. Pure: the times come
/// from the given calendar. The habitual wake times come from Apple Health and are never written to the profile.
public struct SleepPlan: Sendable, Equatable {
    public static let fallAsleepMinutes = 15
    public static let defaultLeadMinutes = 30
    /// A reminder fits between 18:00 on the same evening and 03:00 the next day, bounds included.
    public static let earliestReminderHour = 18
    public static let latestReminderHour = 3
    private static let dayMinutes = 24 * 60

    public let goalMinutes: Int
    public let leadMinutes: Int
    public let reminderEnabled: Bool
    public let chosenWeekdayWake: Int?
    public let chosenWeekendWake: Int?
    public let habitualWeekdayWake: Int?
    public let habitualWeekendWake: Int?

    public init(profile: UserProfile?, wokeUp: [Date], calendar: Calendar) {
        goalMinutes = SleepGoal.minutes(of: profile)
        // Profile values can arrive out of bounds from iCloud: an out-of-range wake time gives way to the habitual one, a lead time
        // outside the choices falls back to the default value.
        leadMinutes = profile?.bedtimeReminderLeadMinutes.flatMap { SettingsService.bedtimeLeadChoices.contains($0) ? $0 : nil }
            ?? Self.defaultLeadMinutes
        reminderEnabled = profile?.bedtimeReminderEnabled ?? false
        chosenWeekdayWake = profile?.weekdayWakeMinutes.flatMap { SettingsService.wakeRange.contains($0) ? $0 : nil }
        chosenWeekendWake = profile?.weekendWakeMinutes.flatMap { SettingsService.wakeRange.contains($0) ? $0 : nil }
        habitualWeekdayWake = HabitualWake.minutes(wokeUp: wokeUp, weekend: false, calendar: calendar)
        habitualWeekendWake = HabitualWake.minutes(wokeUp: wokeUp, weekend: true, calendar: calendar)
    }

    /// The target wake time, in minutes after midnight: the profile's, otherwise the habitual one.
    public func wakeMinutes(weekend: Bool) -> Int? {
        weekend ? (chosenWeekendWake ?? habitualWeekendWake) : (chosenWeekdayWake ?? habitualWeekdayWake)
    }

    /// The recommended bedtime, in minutes after midnight (0…1439), possibly after midnight for an early wake time.
    public func bedtimeMinutes(weekend: Bool) -> Int? {
        guard let wake = wakeMinutes(weekend: weekend) else { return nil }
        let minutes = wake - goalMinutes - Self.fallAsleepMinutes
        return (minutes % Self.dayMinutes + Self.dayMinutes) % Self.dayMinutes
    }

    /// True when the day after the given evening is a Saturday or a Sunday.
    public static func wakesOnWeekend(afterEvening day: Date, calendar: Calendar) -> Bool {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return false }
        let weekday = Weekday(date: next, calendar: calendar)
        return weekday == .saturday || weekday == .sunday
    }

    /// The bedtime of the night following the given evening: the next day's wake time, minus the goal and the time to fall asleep.
    /// The wake time is built in local time, then minutes are subtracted: a clock change evening keeps the right wake time.
    public func bedtime(onEvening day: Date, calendar: Calendar) -> Date? {
        guard let wake = wakeMinutes(weekend: Self.wakesOnWeekend(afterEvening: day, calendar: calendar)),
              let next = calendar.date(byAdding: .day, value: 1, to: day),
              let wakeDate = calendar.date(bySettingHour: wake / 60, minute: wake % 60, second: 0, of: next) else { return nil }
        return calendar.date(byAdding: .minute, value: -(goalMinutes + Self.fallAsleepMinutes), to: wakeDate)
    }

    /// The reminder: `leadMinutes` before bedtime; `nil` outside 18:00 on the same evening … 03:00 the next day, bounds included.
    public func reminderDate(onEvening day: Date, calendar: Calendar) -> Date? {
        guard let bedtime = bedtime(onEvening: day, calendar: calendar),
              let reminder = calendar.date(byAdding: .minute, value: -leadMinutes, to: bedtime),
              let next = calendar.date(byAdding: .day, value: 1, to: day),
              let earliest = calendar.date(bySettingHour: Self.earliestReminderHour, minute: 0, second: 0, of: day),
              let latest = calendar.date(bySettingHour: Self.latestReminderHour, minute: 0, second: 0, of: next),
              reminder >= earliest, reminder <= latest else { return nil }
        return reminder
    }

    /// « 22:45 », « 00:45 », « 07:00 »; the region's time format outside French (« 10:45 PM » in the United States).
    public static func clockText(minutes: Int, locale: Locale = PulseLocale.current) -> String {
        PulseClock.text(minutes: minutes, locale: locale)
    }

    /// True when one of the five sleep settings differs: the goal, the two wake times, the reminder and its lead time.
    public static func settingsChanged(from old: UserProfile, to new: UserProfile) -> Bool {
        old.sleepGoalMinutes != new.sleepGoalMinutes
            || old.weekdayWakeMinutes != new.weekdayWakeMinutes
            || old.weekendWakeMinutes != new.weekendWakeMinutes
            || old.bedtimeReminderEnabled != new.bedtimeReminderEnabled
            || old.bedtimeReminderLeadMinutes != new.bedtimeReminderLeadMinutes
    }
}
