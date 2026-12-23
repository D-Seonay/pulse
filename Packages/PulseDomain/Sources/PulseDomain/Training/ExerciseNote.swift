import Foundation

/// Free note on an exercise, taken during a session.
public struct ExerciseNote: Sendable, Equatable, Codable {
    public var exercise: ExerciseReference
    public var text: String

    public init(exercise: ExerciseReference, text: String) {
        self.exercise = exercise
        self.text = text
    }
}

extension ExerciseNote {
    /// The non-empty notes of `exercise`, without duplicates, one per line in session order; `nil` if there are none. An
    /// exercise present twice in the routine thus keeps the note of each card, and the next session picks them all up.
    public static func merged(_ notes: [ExerciseNote], for exercise: ExerciseReference) -> String? {
        var texts: [String] = []
        for note in notes where note.exercise == exercise {
            let text = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty && !texts.contains(text) { texts.append(text) }
        }
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }
}
