import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// One line of the session to follow at the gym: the exercise, « 3 × 6–10 » (« 3 × 30–60 s » held, in seconds) and the rest that follows.
struct SessionPlanLine: Equatable {
    var name: String
    var prescription: String
    var rest: String

    /// The exercises in session order. In a superset, they chain with no rest up to the last member of the group.
    static func lines(for day: RoutineDay, directory: ExerciseDirectory) -> [SessionPlanLine] {
        let exercises = day.exercises.sorted { $0.order < $1.order }
        return exercises.enumerated().map { index, exercise in
            let next = exercises.indices.contains(index + 1) ? exercises[index + 1] : nil
            let held = directory.info(exercise.exercise)?.tracksDuration ?? false
            return SessionPlanLine(name: name(of: exercise.exercise, directory: directory),
                                   prescription: prescription(exercise, held: held), rest: rest(exercise, next: next))
        }
    }

    /// The name from the directory, archived ones included; a generic name for a reference it does not know.
    static func name(of reference: ExerciseReference, directory: ExerciseDirectory) -> String {
        let fallback = switch reference {
        case .content: String(localized: "Exercice inconnu", bundle: .module)
        case .user: String(localized: "Exercice personnel", bundle: .module)
        }
        return directory.name(of: reference, fallback: fallback)
    }

    /// « 3 × 6–10 », or « 4 × 8 » when the range is not one; « 3 × 30–60 s » for an exercise held in seconds,
    /// « 1 × 10–20 min » for a cardio machine.
    private static func prescription(_ exercise: RoutineExercise, held: Bool) -> String {
        if held { return "\(exercise.sets) × " + SetDurationText.range(min: exercise.repsMin, max: exercise.repsMax) }
        let reps = exercise.repsMin == exercise.repsMax ? "\(exercise.repsMin)" : "\(exercise.repsMin)–\(exercise.repsMax)"
        return "\(exercise.sets) × \(reps)"
    }

    /// « repos 2 min 45 »; « super set, sans repos » before another member of the group, « super set · repos 1 min » after the last.
    private static func rest(_ exercise: RoutineExercise, next: RoutineExercise?) -> String {
        let rest = String(localized: "repos \(PulseFormat.restDuration(seconds: exercise.restSeconds))", bundle: .module)
        guard let group = exercise.supersetGroup else { return rest }
        guard next?.supersetGroup != group else { return String(localized: "super set, sans repos", bundle: .module) }
        return String(localized: "super set · \(rest)", bundle: .module)
    }
}
