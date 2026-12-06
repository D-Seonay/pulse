import Foundation
import PulseDomain

/// « Valider » de la Live Activity (écran verrouillé et Dynamic Island étendue) : coche la série suivante affichée, avec la charge
/// et les répétitions proposées, sans ouvrir l'app. La séance réagit comme à la coche de l'écran de séance : repos lancé,
/// notification, activité mise à jour.
extension ActiveSessionService {
    /// Valide `setID` s'il est encore la série que l'activité propose. Une activité en retard sur la séance (série déjà cochée
    /// dans l'app, autre série devenue la suivante, double appui) ne coche rien : rend `nil`, comme sans séance en cours.
    @discardableResult
    public func validateFromActivity(set setID: UUID) async throws -> LiveSession? {
        try await queue.run {
            guard let loaded = try await self.loadSession(), let target = loaded.activityValidation, target.set == setID else {
                return nil
            }
            return try await self.apply(.validate(exercise: target.exercise, set: target.set), to: loaded)
        }
    }
}

extension LiveSession {
    /// La série que « Valider » de la Live Activity ou de la montre coche : la suivante de la dernière validée. `nil` pour une
    /// séance passée ou sans série à faire.
    var upcomingSet: (exercise: LiveExercise, set: LiveSet)? {
        guard !isPastEntry, let next = nextSet(after: lastCheckedSet) else { return nil }
        let exercise = exercises[next.exerciseIndex]
        return (exercise, exercise.sets[next.setIndex])
    }

    /// La série que « Valider » de la Live Activity coche : la série suivante affichée par l'activité. `nil` pour une séance
    /// passée (sans Live Activity), sans série à faire, ou quand une valeur manque (charge d'un exercice à charge externe,
    /// répétitions ou durée) : l'écran de séance ouvrirait le clavier, l'écran verrouillé ne le peut pas.
    public var activityValidation: (exercise: UUID, set: UUID)? {
        guard let upcoming = upcomingSet, upcoming.set.hasValuesToValidate(in: upcoming.exercise) else { return nil }
        return (upcoming.exercise.id, upcoming.set.id)
    }
}

/// Les valeurs d'une série : charge, répétitions, durée.
struct LiveSetValues: Equatable {
    var weightKg: Double?
    var reps: Int?
    var durationSeconds: Int?
}

extension LiveExercise {
    /// Vrai quand ces valeurs suffisent à valider une série de l'exercice : une charge pour un exercice à charge externe, et
    /// des répétitions, ou une durée pour un exercice chronométré.
    func validates(_ values: LiveSetValues) -> Bool {
        if loadKind == .external, values.weightKg == nil { return false }
        return tracksDuration ? values.durationSeconds != nil : values.reps != nil
    }
}

extension LiveSet {
    /// Les valeurs effectives de la série : modifiées, sinon proposées.
    var effectiveValues: LiveSetValues {
        isEdited
            ? LiveSetValues(weightKg: weightKg, reps: reps, durationSeconds: durationSeconds)
            : LiveSetValues(weightKg: proposed.weightKg, reps: proposed.reps, durationSeconds: proposed.durationSeconds)
    }

    /// Vrai quand la série se valide telle quelle, avec ses valeurs effectives.
    func hasValuesToValidate(in exercise: LiveExercise) -> Bool {
        exercise.validates(effectiveValues)
    }
}
