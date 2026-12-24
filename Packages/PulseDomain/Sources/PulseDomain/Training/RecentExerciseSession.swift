import Foundation

/// A past session seen from one of its exercises: its date, whether it was done in a deload, the exercise's non-warm-up
/// sets in order, and the exercise's note. The suggested loads read its break and repeated failures from it, and the
/// next session takes its note.
public struct RecentExerciseSession: Sendable, Equatable {
    public var startedAt: Date
    public var isDeloaded: Bool
    public var sets: [WorkoutSet]
    public var note: String?

    public init(startedAt: Date, isDeloaded: Bool = false, sets: [WorkoutSet], note: String? = nil) {
        self.startedAt = startedAt
        self.isDeloaded = isDeloaded
        self.sets = sets
        self.note = note
    }

    /// The same reading on a whole session: `nil` when it has no non-warm-up set of the exercise. An exercise done twice
    /// keeps the notes of both cards (`ExerciseNote.merged`).
    public init?(_ session: WorkoutSession, exercise: ExerciseReference) {
        let sets = session.sets.filter { $0.exercise == exercise && $0.setType != .warmup }.sorted { $0.order < $1.order }
        guard !sets.isEmpty else { return nil }
        self.init(startedAt: session.startedAt, isDeloaded: session.isDeloaded, sets: sets,
                  note: ExerciseNote.merged(session.exerciseNotes, for: exercise))
    }
}
