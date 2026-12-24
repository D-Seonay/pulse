import Foundation
import PulseServices

/// The progress of an exercise and of the session, warm-ups included: what lights the ring of a card, celebrates the end of an
/// exercise and makes « Terminer » breathe.
extension LiveExercise {
    /// The completed sets of the exercise.
    var doneSetCount: Int {
        sets.count(where: { $0.completedAt != nil })
    }

    /// True when the exercise has at least one set and all of them are completed.
    var isDone: Bool {
        !sets.isEmpty && sets.allSatisfy { $0.completedAt != nil }
    }
}

extension LiveSession {
    /// True when the session has at least one exercise and all its sets are completed.
    var isDone: Bool {
        !exercises.isEmpty && exercises.allSatisfy(\.isDone)
    }

    /// The set to do now: the first uncompleted one after the last completed one, like the rest banner.
    var upcomingSetID: UUID? {
        nextSet(after: lastCheckedSet).map { exercises[$0.exerciseIndex].sets[$0.setIndex].id }
    }
}
