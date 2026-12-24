import Foundation
import PulseDomain
import PulseServices

// Replacing an exercise (spec M4 §19.3). Outside the class body, which hits SwiftLint's length limit.
extension LiveSessionModel {
    /// The alternatives to the exercise, planned with their suggested load (spec M4 §19.3); none if the read fails.
    public func replacementOptions(for exercise: UUID, reason: ReplacementReason) async -> [ReplacementOption] {
        do {
            return try await environment.service.replacementOptions(for: exercise, reason: reason)
        } catch {
            errorMessage = Self.saveFailure
            return []
        }
    }

    /// The exercises already done, planned or replaced in the session: the library opened to replace hides them.
    public var usedExercises: Set<ExerciseReference> {
        session.usedExercises
    }

    /// Replaces the exercise with an already planned alternative. No effect during another replacement.
    public func replace(_ exercise: UUID, with replacement: LiveExercise) async {
        await replacing {
            self.focus(nil)
            await self.perform(.replaceExercise(exercise, with: replacement))
        }
    }

    /// Replaces the exercise with one picked from the library. No effect during another replacement.
    public func replace(_ exercise: UUID, withPicked reference: ExerciseReference, reason: ReplacementReason) async {
        await replacing {
            do {
                guard let replacement = try await self.environment.service.replacement(for: exercise, with: reference,
                                                                                       reason: reason) else { return }
                self.focus(nil)
                await self.perform(.replaceExercise(exercise, with: replacement))
            } catch {
                self.errorMessage = Self.saveFailure
            }
        }
    }

    /// A single replacement at a time (issue #204): the flag is raised before the first await, on the main thread, and a second tap
    /// arriving while the first is saving does nothing. The « Remplacer » sheet reads it to gray out its rows.
    private func replacing(_ work: () async -> Void) async {
        guard !isReplacing else { return }
        isReplacing = true
        defer { isReplacing = false }
        await work()
    }
}
