import Foundation
@testable import LiveSessionFeature
import PulseContent
import PulseDomain
import PulseLocaleTesting
import Testing

/// « Voir le mouvement » in a session (#183): the illustration of a catalog exercise, nothing for a custom exercise.
struct LiveMovementTests {
    @Test func catalogExerciseShowsItsIllustration() throws {
        let movement = try #require(LiveMovement(reference: .content(id: "lat-pulldown-cable"), library: .bundled))
        #expect(movement.illustration.id == "lat-pulldown")
        #expect(movement.equipment == .cable)
        #expect(movement.primaryMuscles == [.lats])
    }

    @Test func userOrUnknownExerciseShowsNothing() {
        #expect(LiveMovement(reference: .user(id: UUID()), library: .bundled) == nil)
        #expect(LiveMovement(reference: .content(id: "does-not-exist"), library: .bundled) == nil)
    }

    @Test func hintFollowsTheToggle() {
        #expect(LiveExerciseDetails.movementToggleHint(isShowing: false) == "Montre une silhouette qui fait le mouvement")
        #expect(LiveExerciseDetails.movementToggleHint(isShowing: true) == "Masque la silhouette")
        AppLanguage.inEnglish {
            #expect(LiveExerciseDetails.movementToggleHint(isShowing: true) == "Hides the figure")
        }
    }

    @Test func toggleTextInFrenchAndEnglish() {
        #expect(LiveExerciseDetails.movementToggleText(isShowing: false) == "Voir le mouvement")
        #expect(LiveExerciseDetails.movementToggleText(isShowing: true) == "Masquer le mouvement")
        AppLanguage.inEnglish {
            #expect(LiveExerciseDetails.movementToggleText(isShowing: false) == "Show the movement")
            #expect(LiveExerciseDetails.movementToggleText(isShowing: true) == "Hide the movement")
        }
    }
}
