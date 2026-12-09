import Foundation
import PulseContent
import PulseDomain

/// Les filtres de la bibliothèque : un groupe musculaire, un muscle précis, un ou plusieurs matériels, polyarticulaire ou
/// isolé, un côté à la fois, les favoris seulement. Un critère vide laisse tout passer.
public struct ExerciseFilter: Sendable, Equatable {
    /// Polyarticulaire ou d'isolation.
    public enum Kind: Sendable, Hashable, CaseIterable {
        case compound
        case isolation
    }

    /// Le groupe d'au moins un muscle principal.
    public var group: MuscleGroup?
    /// Un muscle principal précis.
    public var muscle: Muscle?
    /// Les matériels acceptés ; vide pour tous.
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

    /// Le nombre de critères posés en plus du groupe : le badge du bouton « Filtres ».
    public var refinementCount: Int {
        [muscle != nil, kind != nil, unilateralOnly, favoritesOnly].filter { $0 }.count + equipment.count
    }

    /// Vrai quand aucun critère n'est posé, groupe compris.
    public var isEmpty: Bool {
        group == nil && refinementCount == 0
    }

    /// Change de groupe en oubliant le muscle précis s'il n'en fait pas partie.
    public mutating func select(group: MuscleGroup?) {
        self.group = group
        if let muscle, let group, MuscleGroup(muscle) != group { self.muscle = nil }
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
