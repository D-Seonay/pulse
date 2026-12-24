import Foundation
import PulseContent
import PulseDomain

/// The library filters: a muscle group, a specific muscle, one or more equipment types, compound or isolation, one side at
/// a time, favorites only. An empty criterion lets everything through.
public struct ExerciseFilter: Sendable, Equatable {
    /// Compound or isolation.
    public enum Kind: Sendable, Hashable, CaseIterable {
        case compound
        case isolation
    }

    /// The group of at least one primary muscle.
    public var group: MuscleGroup?
    /// A specific primary muscle.
    public var muscle: Muscle?
    /// The accepted equipment; empty for all.
    public var equipment: Set<Equipment>
    public var kind: Kind?
    public var unilateralOnly: Bool
    public var favoritesOnly: Bool

    public init(group: MuscleGroup? = nil, muscle: Muscle? = nil, equipment: Set<Equipment> = [], kind: Kind? = nil,
                unilateralOnly: Bool = false, favoritesOnly: Bool = false) {
        self.group = group
        self.muscle = muscle
        self.equipment = equipment
        self.kind = kind
        self.unilateralOnly = unilateralOnly
        self.favoritesOnly = favoritesOnly
    }

    /// The number of criteria set besides the group: the badge of the « Filtres » button.
    public var refinementCount: Int {
        [muscle != nil, kind != nil, unilateralOnly, favoritesOnly].filter { $0 }.count + equipment.count
    }

    /// True when no criterion is set, group included.
    public var isEmpty: Bool {
        group == nil && refinementCount == 0
    }

    /// True when neither a group nor a specific muscle is set: the « Tous » chip is lit. A muscle chosen in the sheet without a
    /// group already filters the list, so « Tous » must not look selected.
    public var coversAllMuscles: Bool {
        group == nil && muscle == nil
    }

    /// Changes the group and forgets the specific muscle if it is not part of it. With no group (« Tous »), the muscle is
    /// forgotten too: « Tous » must not look selected while the list stays filtered on a muscle.
    public mutating func select(group: MuscleGroup?) {
        self.group = group
        guard let muscle else { return }
        if let group, MuscleGroup(muscle) == group { return }
        self.muscle = nil
    }

    public func admits(_ exercise: ExerciseInfo, isFavorite: Bool) -> Bool {
        if let group, !exercise.primaryMuscles.contains(where: { MuscleGroup($0) == group }) { return false }
        if let muscle, !exercise.primaryMuscles.contains(muscle) { return false }
        if !equipment.isEmpty, !equipment.contains(exercise.equipment) { return false }
        if let kind, exercise.isCompound != (kind == .compound) { return false }
        if unilateralOnly, !exercise.isUnilateral { return false }
        if favoritesOnly, !isFavorite { return false }
        return true
    }
}
