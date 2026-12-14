import Foundation
import PulseDomain
import PulseServices

// Remplacer un exercice (spec M4 §19.3). Hors du corps de la classe, qui touche la limite de longueur de SwiftLint.
extension LiveSessionModel {
    /// Les alternatives à l'exercice, planifiées avec leur charge proposée (spec M4 §19.3) ; aucune si la lecture échoue.
    public func replacementOptions(for exercise: UUID, reason: ReplacementReason) async -> [ReplacementOption] {
        do {
            return try await environment.service.replacementOptions(for: exercise, reason: reason)
        } catch {
            errorMessage = Self.saveFailure
            return []
        }
    }

    /// Les exercices déjà faits, prévus ou remplacés dans la séance : la bibliothèque ouverte pour remplacer les cache.
    public var usedExercises: Set<ExerciseReference> {
        session.usedExercises
    }

    /// Remplace l'exercice par une alternative déjà planifiée. Sans effet pendant un autre remplacement.
    public func replace(_ exercise: UUID, with replacement: LiveExercise) async {
        await replacing {
            self.focus(nil)
            await self.perform(.replaceExercise(exercise, with: replacement))
        }
    }

    /// Remplace l'exercice par un exercice choisi dans la bibliothèque. Sans effet pendant un autre remplacement.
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

    /// Un seul remplacement à la fois (issue #204) : le drapeau est levé avant la première attente, sur le fil principal, et un
    /// second appui arrivé pendant l'enregistrement du premier ne fait rien. La feuille « Remplacer » le lit pour griser ses
    /// lignes.
    private func replacing(_ work: () async -> Void) async {
        guard !isReplacing else { return }
        isReplacing = true
        defer { isReplacing = false }
        await work()
    }
}
