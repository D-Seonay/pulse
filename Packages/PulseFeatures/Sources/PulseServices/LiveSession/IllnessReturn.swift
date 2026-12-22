import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The exercises that come back for the first time after a training break taken for illness: their loads drop by 10 %
/// (`LoadDropRule`). Only the breaks that ended in the last `windowDays` days count; past that, the usual layoff rule takes over.
public enum IllnessReturn {
    /// How long after the end of an illness break the first session of an exercise is still lighter.
    public static let windowDays = 28

    /// The illness break that ended most recently before `start`, within `windowDays` days, or `nil`.
    public static func lastBreak(_ breaks: [TrainingBreak], before start: Date, calendar: Calendar) -> TrainingBreak? {
        let day = calendar.startOfDay(for: start)
        return breaks
            .filter { $0.reason == .illness }
            .filter { pause in
                let resume = pause.resumeDay(calendar: calendar)
                return resume <= day && LoadDropRule.calendarDays(from: resume, to: day, calendar: calendar) < windowDays
            }
            .max { $0.lastDay < $1.lastDay }
    }

    /// The exercises of `recent` last done before the end of that break: each one's first session back is lighter. An exercise
    /// never done before has no load to lower.
    public static func exercises(recent: [ExerciseReference: [RecentExerciseSession]], breaks: [TrainingBreak], start: Date,
                                 calendar: Calendar) -> Set<ExerciseReference> {
        guard let pause = lastBreak(breaks, before: start, calendar: calendar) else { return [] }
        let resume = pause.resumeDay(calendar: calendar)
        return Set(recent.compactMap { reference, sessions in
            guard let last = sessions.first, last.startedAt < resume else { return nil }
            return reference
        })
    }
}
