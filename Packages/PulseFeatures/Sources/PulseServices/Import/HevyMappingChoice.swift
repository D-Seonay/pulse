import Foundation
import PulseDomain

/// A custom exercise to create for an unknown Hevy name: what the import guessed, to review before creating.
public struct UserExerciseDraft: Sendable, Equatable, Codable {
    public var name: String
    public var primaryMuscle: Muscle
    public var secondaryMuscles: [Muscle]
    public var equipment: Equipment
    public var pattern: MovementPattern
    public var region: BodyRegion
    public var loadKind: LoadKind
    public var isUnilateral: Bool
    public var needsReview: Bool

    public init(name: String, primaryMuscle: Muscle, secondaryMuscles: [Muscle], equipment: Equipment, pattern: MovementPattern,
                region: BodyRegion, loadKind: LoadKind, isUnilateral: Bool, needsReview: Bool) {
        self.name = name
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.pattern = pattern
        self.region = region
        self.loadKind = loadKind
        self.isUnilateral = isUnilateral
        self.needsReview = needsReview
    }

    /// The custom exercise: 2.5 kg increment (5 kg for the lower body), 90 s rest, compound for pushes, pulls, squats and
    /// hinges.
    public func userExercise(id: UUID, now: Date) -> UserExercise {
        UserExercise(id: id, name: name, primaryMuscle: primaryMuscle, secondaryMuscles: secondaryMuscles, equipment: equipment,
                     pattern: pattern, region: region, isUnilateral: isUnilateral, defaultIncrementKg: region == .lower ? 5 : 2.5,
                     defaultRestSeconds: 90, loadKind: loadKind, isCompound: Self.compoundPatterns.contains(pattern),
                     createdAt: now, updatedAt: now)
    }

    private static let compoundPatterns: Set<MovementPattern> = [
        .horizontalPush, .verticalPush, .horizontalPull, .verticalPull, .squat, .hinge
    ]
}

/// What a Hevy exercise name becomes at import.
public enum HevyMappingChoice: Sendable, Equatable, Codable {
    /// An exercise from the bundled content.
    case content(id: String)
    /// An existing custom exercise.
    case user(id: UUID)
    /// A custom exercise to create.
    case create(UserExerciseDraft)
    /// The sets of this name are not imported.
    case ignore
}
