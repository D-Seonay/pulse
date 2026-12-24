import Foundation
import PulseContent
import PulseDomain

/// The weighted sets of a muscle over the last 7 days: 1 per working set where it is primary, 0.5 where it is secondary (like
/// `SessionRecap` and the Muscles view).
public enum MuscleWeekLoad {
    /// The usual reference of sets per week to make a muscle progress.
    public static let recommendedWeeklySets = 10.0...20.0
    static let days = 7

    public static func sets(for muscle: Muscle, in sessions: [WorkoutSession], directory: ExerciseDirectory, now: Date,
                            calendar: Calendar) -> Double {
        let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        let working = sessions
            .filter { $0.kind == .strength && $0.status == .completed && start <= $0.startedAt && $0.startedAt <= now }
            .flatMap(\.sets)
            .filter { $0.setType != .warmup }
        return SessionRecap.muscleWeights(of: working, directory: directory)[muscle] ?? 0
    }

    /// The start of the window, to read only the useful sessions.
    public static func windowStart(now: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -days, to: now) ?? now
    }
}
