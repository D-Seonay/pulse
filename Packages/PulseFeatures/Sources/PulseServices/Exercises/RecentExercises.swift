import Foundation
import PulseDomain

/// The recently practiced exercises, to offer them at the top of the library.
public enum RecentExercises {
    /// The exercises of the sessions of the last `days` days, from newest to oldest, without duplicates.
    public static func references(in sessions: [WorkoutSession], now: Date, calendar: Calendar, days: Int = 30) -> [ExerciseReference] {
        guard let start = calendar.date(byAdding: .day, value: -days, to: now) else { return [] }
        var seen: Set<ExerciseReference> = []
        var references: [ExerciseReference] = []
        for session in sessions.filter({ $0.startedAt >= start }).sorted(by: { $0.startedAt > $1.startedAt }) {
            for set in session.sets.sorted(by: { $0.order < $1.order }) where seen.insert(set.exercise).inserted {
                references.append(set.exercise)
            }
        }
        return references
    }
}
