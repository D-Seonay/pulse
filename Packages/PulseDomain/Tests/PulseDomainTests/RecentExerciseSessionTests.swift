import Foundation
import PulseDomain
import Testing

/// A past session seen from an exercise: its non-warm-up sets and its note, carried over by the next session.
struct RecentExerciseSessionTests {
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let row = ExerciseReference.content(id: "row")

    private func session(notes: [ExerciseNote]) -> WorkoutSession {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let set = WorkoutSet(order: 0, exercise: bench, exerciseName: "Bench", setType: .working, actualWeightKg: 60,
                             actualReps: 8)
        return WorkoutSession(startedAt: start, kind: .strength, source: .pulse, status: .completed, title: "Push",
                              exerciseNotes: notes, sets: [set], createdAt: start, updatedAt: start)
    }

    @Test func theSameExerciseTwiceKeepsBothNotes() {
        // The bench twice in the routine: the note edited on the second card is not lost.
        let notes = [ExerciseNote(exercise: bench, text: "Banc cran 3"), ExerciseNote(exercise: row, text: "Sangles"),
                     ExerciseNote(exercise: bench, text: "Prise serrée")]
        #expect(RecentExerciseSession(session(notes: notes), exercise: bench)?.note == "Banc cran 3\nPrise serrée")
    }

    @Test func identicalOrEmptyNotesAreNotRepeated() {
        let notes = [ExerciseNote(exercise: bench, text: "Banc cran 3"), ExerciseNote(exercise: bench, text: " "),
                     ExerciseNote(exercise: bench, text: "Banc cran 3")]
        #expect(RecentExerciseSession(session(notes: notes), exercise: bench)?.note == "Banc cran 3")
        #expect(RecentExerciseSession(session(notes: [ExerciseNote(exercise: bench, text: "")]), exercise: bench)?.note == nil)
    }
}
