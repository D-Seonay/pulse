import Foundation
import PulseDomain

/// When to announce the morning score, and with what text.
public enum MorningNotificationRule {
    /// 10 am, in minutes after midnight.
    public static let defaultDeadlineMinutes = 600
    /// A score without the night's sleep is partial (#199): HRV and resting heart rate can arrive before the watch delivers
    /// sleep, and the notification then kept a figure that the full score later corrected. That score is not sent right away:
    /// it is scheduled for one hour before the deadline (9 am for a 10 am deadline), and replaced by an immediate
    /// notification as soon as the full score arrives. Without another Apple Health delivery, it still rings, at the scheduled
    /// time. Nothing rings twice: a replaced pending notification does not ring, and once the scheduled time has passed,
    /// nothing is sent that day.
    public static let partialScoreLeadMinutes = 60

    private static let dayStartHour = 4

    /// What to announce, and when: right away (`fireDate` nil), or at `fireDate`.
    public struct Announcement: Sendable, Equatable {
        public var message: MorningScoreMessage
        public var fireDate: Date?
    }

    // swiftlint:disable function_parameter_count
    /// An announcement only if the score is measured and from today, the preference is on, the app has not been opened for 4 h,
    /// nothing was announced today, and `now` is before the deadline.
    /// - With the night's sleep: right away.
    /// - With no sleep at all: scheduled for `partialScoreLeadMinutes` before the deadline; past that time, right away.
    /// - Incomplete night (some sleep recorded, but too little to count, #197): right away, the sleep will not come.
    /// `pendingAt`: the time of the notification already scheduled for later; once past, it has rung and nothing is sent.
    public static func announcement(recovery: DailyRecovery, session: TodaySession, profile: UserProfile, lastOpenedAt: Date?,
                                    lastNotifiedDay: Date?, pendingAt: Date?, now: Date, calendar: Calendar) -> Announcement? {
        guard !recovery.isEstimated, profile.morningScoreNotification,
              calendar.isDate(recovery.day, inSameDayAs: now) else { return nil }
        if let lastNotifiedDay, calendar.isDate(lastNotifiedDay, inSameDayAs: now) { return nil }
        if let pendingAt, calendar.isDate(pendingAt, inSameDayAs: now), pendingAt <= now { return nil }
        // Local clock hours, not durations since midnight: daylight saving change days depend on them.
        if let lastOpenedAt, let openedSince = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: now),
           lastOpenedAt >= openedSince { return nil }
        let deadlineMinutes = profile.morningScoreDeadlineMinutes ?? defaultDeadlineMinutes
        guard let deadline = calendar.date(bySettingHour: deadlineMinutes / 60, minute: deadlineMinutes % 60, second: 0, of: now),
              now < deadline else { return nil }
        let score = Int(recovery.score.rounded())
        let sentence = "\(score) · \(recovery.category.sentenceName)"
        // During a training break there is no session to lighten.
        let isPaused = profile.trainingBreaks.covering(now, calendar: calendar) != nil
        let body = session.isLightened && !isPaused ? String(localized: "\(sentence), séance allégée", bundle: .module) : sentence
        let message = MorningScoreMessage(title: String(localized: "Ton score du matin est prêt", bundle: .module), body: body)
        // With no sleep recorded at all, it may still arrive: we wait, the notification is scheduled for later.
        let sleepMayStillCome = recovery.missingFactors.contains(.sleep) && recovery.asleepMinutes == nil
        if sleepMayStillCome, let waitUntil = calendar.date(byAdding: .minute, value: -partialScoreLeadMinutes, to: deadline),
           now < waitUntil {
            return Announcement(message: message, fireDate: waitUntil)
        }
        return Announcement(message: message, fireDate: nil)
    }
    // swiftlint:enable function_parameter_count
}
