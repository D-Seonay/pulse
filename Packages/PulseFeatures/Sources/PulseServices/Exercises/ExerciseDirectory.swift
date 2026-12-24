import Foundation
import PulseContent
import PulseDomain

/// The exercise directory: the bundled content and the user's exercises, resolved by `ExerciseReference`.
/// A removed or archived exercise can still be resolved (older sets still name it) but is no longer offered.
public struct ExerciseDirectory: Sendable {
    private let byReference: [ExerciseReference: ExerciseInfo]
    /// The exercises offered, in content order then in the user's list order.
    public let active: [ExerciseInfo]

    public init(library: ContentLibrary, userExercises: [UserExercise]) {
        let content = library.exercises.map { ExerciseInfo(content: $0, illustration: library.illustration(for: $0)) }
        let infos = content + userExercises.map(ExerciseInfo.init(user:))
        byReference = Dictionary(infos.map { ($0.reference, $0) }, uniquingKeysWith: { first, _ in first })
        active = infos.filter(\.isActive)
    }

    public func info(_ reference: ExerciseReference) -> ExerciseInfo? {
        byReference[reference]
    }

    /// The French name of the exercise, or `fallback` (the name saved with the set) for an unknown reference.
    public func name(of reference: ExerciseReference, fallback: String) -> String {
        byReference[reference]?.name ?? fallback
    }

    /// What the entered load stands for; an external load for an unknown reference.
    public func loadKind(of reference: ExerciseReference) -> LoadKind {
        byReference[reference]?.loadKind ?? .external
    }
}
