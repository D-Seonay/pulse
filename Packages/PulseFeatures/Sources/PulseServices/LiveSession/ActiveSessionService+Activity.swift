import Foundation
import PulseDomain

/// « Valider » of the Live Activity (Lock Screen and expanded Dynamic Island): checks the next set shown, with the proposed load
/// and reps, without opening the app. The session reacts as to a check on the live session screen: rest started,
/// notification, activity updated.
extension ActiveSessionService {
    /// Validates `setID` if it is still the set the activity proposes. An activity behind the session (set already checked
    /// in the app, another set now next, double tap) checks nothing: returns `nil`, as with no session in progress.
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
    /// The set that « Valider » of the Live Activity checks: the next set shown by the activity. `nil` for a past session
    /// (without Live Activity), with no set to do, or when a value is missing (load of an external-load exercise,
    /// reps or duration): the live session screen would open the keyboard, the Lock Screen cannot.
    public var activityValidation: (exercise: UUID, set: UUID)? {
        guard !isPastEntry, let next = nextSet(after: lastCheckedSet) else { return nil }
        let exercise = exercises[next.exerciseIndex]
        let set = exercise.sets[next.setIndex]
        guard set.hasValuesToValidate(in: exercise) else { return nil }
        return (exercise.id, set.id)
    }
}

extension LiveSet {
    /// True when the set validates as is: its values (the proposal as long as it is not edited) carry a load for an
    /// external-load exercise, and reps, or a duration for a timed exercise.
    func hasValuesToValidate(in exercise: LiveExercise) -> Bool {
        let weightKg = isEdited ? self.weightKg : proposed.weightKg
        if exercise.loadKind == .external, weightKg == nil { return false }
        return exercise.tracksDuration
            ? (isEdited ? durationSeconds : proposed.durationSeconds) != nil
            : (isEdited ? reps : proposed.reps) != nil
    }
}
