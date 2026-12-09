import Foundation
import PulseContent
import PulseDomain

/// Les séries pondérées d'un muscle sur les 7 derniers jours : 1 par série de travail où il est principal, 0,5 où il est
/// secondaire (comme `SessionRecap` et la vue Muscles).
public enum MuscleWeekLoad {
    /// Le repère courant de séries par semaine pour faire progresser un muscle.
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

    /// Le début de la fenêtre, pour ne lire que les séances utiles.
    public static func windowStart(now: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -days, to: now) ?? now
    }
}
