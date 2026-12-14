import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Une ligne de la séance à suivre en salle : l'exercice, « 3 × 6–10 » (« 3 × 30–60 s » tenu en secondes) et le repos qui suit.
struct SessionPlanLine: Equatable {
    var name: String
    var prescription: String
    var rest: String

    /// Les exercices dans l'ordre de la séance. Dans un super set, on enchaîne sans repos jusqu'au dernier membre du groupe.
    static func lines(for day: RoutineDay, directory: ExerciseDirectory) -> [SessionPlanLine] {
        let exercises = day.exercises.sorted { $0.order < $1.order }
        return exercises.enumerated().map { index, exercise in
            let next = exercises.indices.contains(index + 1) ? exercises[index + 1] : nil
            let held = directory.info(exercise.exercise)?.tracksDuration ?? false
            return SessionPlanLine(name: name(of: exercise.exercise, directory: directory),
                                   prescription: prescription(exercise, held: held), rest: rest(exercise, next: next))
        }
    }

    /// Le nom de l'annuaire, archivés compris ; un nom générique pour une référence qu'il ne connaît pas.
    static func name(of reference: ExerciseReference, directory: ExerciseDirectory) -> String {
        let fallback = switch reference {
        case .content: String(localized: "Exercice inconnu", bundle: .module)
        case .user: String(localized: "Exercice personnel", bundle: .module)
        }
        return directory.name(of: reference, fallback: fallback)
    }

    /// « 3 × 6–10 », ou « 4 × 8 » quand la fourchette n'en est pas une ; « 3 × 30–60 s » pour un exercice tenu en secondes,
    /// « 1 × 10–20 min » pour une machine de cardio.
    private static func prescription(_ exercise: RoutineExercise, held: Bool) -> String {
        if held { return "\(exercise.sets) × " + SetDurationText.range(min: exercise.repsMin, max: exercise.repsMax) }
        let reps = exercise.repsMin == exercise.repsMax ? "\(exercise.repsMin)" : "\(exercise.repsMin)–\(exercise.repsMax)"
        return "\(exercise.sets) × \(reps)"
    }

    /// « repos 2 min 45 » ; « super set, sans repos » avant un autre membre du groupe, « super set · repos 1 min » après le dernier.
    private static func rest(_ exercise: RoutineExercise, next: RoutineExercise?) -> String {
        let rest = String(localized: "repos \(PulseFormat.restDuration(seconds: exercise.restSeconds))", bundle: .module)
        guard let group = exercise.supersetGroup else { return rest }
        guard next?.supersetGroup != group else { return String(localized: "super set, sans repos", bundle: .module) }
        return String(localized: "super set · \(rest)", bundle: .module)
    }
}
