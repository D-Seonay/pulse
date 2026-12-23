import Foundation
import PulseContent
import PulseDomain

/// What the library and the screens know about an exercise, whether it comes from the bundled content or from the user.
public struct ExerciseInfo: Sendable, Equatable, Identifiable {
    public var reference: ExerciseReference
    public var name: String
    public var englishName: String?
    public var primaryMuscles: [Muscle]
    public var secondaryMuscles: [Muscle]
    public var equipment: Equipment
    public var pattern: MovementPattern
    public var region: BodyRegion
    public var isCompound: Bool
    public var isUnilateral: Bool
    public var loadKind: LoadKind
    public var defaultIncrementKg: Double
    public var defaultRestSeconds: Int
    public var tracksDuration: Bool
    /// True for an exercise neither removed from the content nor archived by the user.
    public var isActive: Bool
    /// The catalog entry (instructions, mistakes, alternatives, risk areas); nil for a user exercise.
    public var content: Exercise?
    /// The figure that shows the movement (#183); nil for a user exercise or one without an illustration, the screen then
    /// falls back on the movement symbol.
    public var illustration: ExerciseIllustration?

    public var id: ExerciseReference { reference }

    /// The group of the first primary muscle.
    public var group: MuscleGroup {
        primaryMuscles.first.map(MuscleGroup.init) ?? .core
    }

    public init(content exercise: Exercise, illustration: ExerciseIllustration? = nil) {
        reference = .content(id: exercise.id)
        name = exercise.name.localized
        englishName = exercise.name.en
        primaryMuscles = exercise.primaryMuscles
        secondaryMuscles = exercise.secondaryMuscles
        equipment = exercise.equipment
        pattern = exercise.pattern
        region = exercise.region
        isCompound = exercise.isCompound
        isUnilateral = exercise.isUnilateral
        loadKind = exercise.loadKind
        defaultIncrementKg = exercise.defaultIncrementKg
        defaultRestSeconds = exercise.defaultRestSeconds
        tracksDuration = exercise.tracksDuration
        isActive = !exercise.retired
        content = exercise
        self.illustration = illustration
    }

    public init(user exercise: UserExercise) {
        reference = .user(id: exercise.id)
        name = exercise.name
        englishName = nil
        primaryMuscles = [exercise.primaryMuscle]
        secondaryMuscles = exercise.secondaryMuscles
        equipment = exercise.equipment
        pattern = exercise.pattern
        region = exercise.region
        isCompound = exercise.isCompound
        isUnilateral = exercise.isUnilateral
        loadKind = exercise.loadKind
        defaultIncrementKg = exercise.defaultIncrementKg
        defaultRestSeconds = exercise.defaultRestSeconds
        tracksDuration = exercise.tracksDuration
        isActive = !exercise.isArchived
        content = nil
        illustration = nil
    }
}
