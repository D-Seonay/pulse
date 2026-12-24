import Foundation
import PulseDomain

/// The three quick answers of the check-in reminder, usable from the notification, and the check-in each one saves.
public enum CheckInQuickAnswer: String, Sendable, CaseIterable {
    case good
    case average
    case tired

    /// « En forme »: 3 everywhere (score 75). « Moyen »: 2 everywhere (50). « Fatigué »: sleep and motivation at 1, saying nothing
    /// about soreness (2) (34).
    public var answers: CheckInAnswers {
        switch self {
        case .good: CheckInAnswers(sleep: 3, pain: 3, motivation: 3)
        case .average: CheckInAnswers(sleep: 2, pain: 2, motivation: 2)
        case .tired: CheckInAnswers(sleep: 1, pain: 2, motivation: 1)
        }
    }

    public var title: String {
        switch self {
        case .good: String(localized: "En forme", bundle: .module)
        case .average: String(localized: "Moyen", bundle: .module)
        case .tired: String(localized: "Fatigué", bundle: .module)
        }
    }
}

/// The check-in reminder setting, kept per device: on by default (it only fires without watch data), at the usual wake
/// time unless a time is chosen.
public struct CheckInReminderSettings: Sendable, Equatable {
    public var enabled: Bool
    /// The chosen time, in minutes after midnight; `nil`: at the usual wake time.
    public var chosenMinutes: Int?

    public init(enabled: Bool = true, chosenMinutes: Int? = nil) {
        self.enabled = enabled
        self.chosenMinutes = chosenMinutes
    }
}

/// What the reminder reads for the day: the watch data, the day's check-in or measured score, and the usual wake times.
public struct CheckInReminderContext: Sendable, Equatable {
    /// The latest HRV or resting heart rate sample; `nil` if there is none.
    public var lastWatchSample: Date?
    public var onboardingCompletedAt: Date?
    /// True if today already has a check-in or a measured score.
    public var doneToday: Bool
    /// The usual wake time (or the one chosen in Sleep) on weekdays and on weekends, in minutes after midnight.
    public var weekdayWake: Int?
    public var weekendWake: Int?

    public init(lastWatchSample: Date?, onboardingCompletedAt: Date?, doneToday: Bool, weekdayWake: Int? = nil,
                weekendWake: Int? = nil) {
        self.lastWatchSample = lastWatchSample
        self.onboardingCompletedAt = onboardingCompletedAt
        self.doneToday = doneToday
        self.weekdayWake = weekdayWake
        self.weekendWake = weekendWake
    }
}

/// When to ask « Comment tu te sens ? » of someone without a watch: with no HRV or resting heart rate, the day's score goes
/// through the check-in, and the morning notification (measured score only) never fires.
public enum CheckInReminderRule {
    /// The days without watch data after which the reminder is offered.
    public static let silentWatchDays = 3
    /// The mornings scheduled ahead: today and tomorrow. An already scheduled reminder is only cancelled at a reschedule, which
    /// a locked iPhone prevents (Apple Health unreadable): a watch put on at night lets at most these reminders fire. A quick
    /// answer, opening the app or a background run reschedule and extend the sequence; with none of the three, the reminders
    /// stop after two mornings without an answer.
    public static let horizonDays = 2
    /// 8 am, with no known usual wake time.
    public static let defaultMinutes = 8 * 60
    /// The times that can be chosen: from 5 am to 11 am, every half hour.
    public static let choices = Array(stride(from: 5 * 60, through: 11 * 60, by: 30))

    public static var title: String { String(localized: "Comment tu te sens ?", bundle: .module) }
    public static var body: String { String(localized: "Réponds d'un geste : Pulse estime ton score du jour.", bundle: .module) }

    /// True when no watch data has arrived for `silentWatchDays` days, counted from the end of onboarding at the earliest: a
    /// new profile has time to receive its first measurements. False until onboarding is finished.
    public static func isOffered(lastWatchSample: Date?, onboardingCompletedAt: Date?, now: Date, calendar: Calendar) -> Bool {
        guard let onboardingCompletedAt else { return false }
        let reference = max(lastWatchSample ?? onboardingCompletedAt, onboardingCompletedAt)
        let silent = calendar.dateComponents([.day], from: calendar.startOfDay(for: reference), to: calendar.startOfDay(for: now))
        return (silent.day ?? 0) >= silentWatchDays
    }

    /// True while the day's check-in is still to be asked: setting on, reminder offered, neither check-in nor measured score
    /// today. The reminder time does not matter: once past, the day's reminder stays in the notification center until the
    /// check-in is done.
    public static func isNeededToday(settings: CheckInReminderSettings, context: CheckInReminderContext, now: Date,
                                     calendar: Calendar) -> Bool {
        settings.enabled && !context.doneToday
            && isOffered(lastWatchSample: context.lastWatchSample, onboardingCompletedAt: context.onboardingCompletedAt, now: now,
                         calendar: calendar)
    }

    /// One reminder per morning of the next `horizonDays` days, at the chosen time, otherwise at the usual wake time,
    /// otherwise at 8 am; none if the setting is off or the reminder is not offered. Today has none if a check-in or a
    /// measured score already exists, or if the time has passed.
    public static func reminders(settings: CheckInReminderSettings, context: CheckInReminderContext, now: Date,
                                 calendar: Calendar) -> [CheckInReminder] {
        guard settings.enabled,
              isOffered(lastWatchSample: context.lastWatchSample, onboardingCompletedAt: context.onboardingCompletedAt, now: now,
                        calendar: calendar) else { return [] }
        let today = calendar.startOfDay(for: now)
        let planned = (0..<horizonDays).compactMap { offset -> CheckInReminder? in
            guard offset > 0 || !context.doneToday,
                  let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let weekday = Weekday(date: day, calendar: calendar)
            let wake = weekday == .saturday || weekday == .sunday ? context.weekendWake : context.weekdayWake
            let minutes = settings.chosenMinutes ?? wake ?? defaultMinutes
            guard let fire = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
                  fire > now else { return nil }
            return CheckInReminder(day: day, fireDate: fire, title: title, body: body)
        }
        return NotificationBudget.soonest(planned, for: .checkIn, fireDate: \.fireDate)
    }
}
