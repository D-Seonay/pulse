import Foundation
import PulseDomain

/// Ce qu'une alternative fait travailler autrement que l'exercice de départ : les muscles qui deviennent principaux, ceux
/// qui ne le sont plus, et le passage à un côté à la fois ou à un mouvement isolé.
public struct ExerciseDifference: Sendable, Equatable {
    /// Muscles principaux de l'alternative qui ne l'étaient pas dans l'exercice de départ.
    public var more: [Muscle]
    /// Muscles principaux de l'exercice de départ qui ne le sont plus dans l'alternative.
    public var less: [Muscle]
    /// Vrai quand l'alternative se fait un côté à la fois et pas l'exercice de départ ; faux pour l'inverse ; nul sinon.
    public var unilateral: Bool?
    /// Vrai quand l'alternative est polyarticulaire et pas l'exercice de départ ; faux pour l'inverse ; nul sinon.
    public var compound: Bool?
    /// Ce que change le passage à un autre matériel ; nul quand le matériel ne change pas la façon de travailler.
    public var equipment: EquipmentShift?

    /// Le changement de matériel qui se sent pendant la série.
    public enum EquipmentShift: Sendable, Equatable {
        /// Vers une machine ou une barre guidée : la trajectoire est imposée, moins de stabilisation.
        case guided
        /// Vers une poulie : la tension reste du début à la fin du mouvement.
        case constantTension
        /// Vers des haltères pour le haut du corps : chaque bras travaille seul, avec plus d'amplitude.
        case independentArms
        /// D'une machine ou d'une poulie vers des charges libres : plus de muscles stabilisateurs.
        case freeWeight
    }

    public init(more: [Muscle] = [], less: [Muscle] = [], unilateral: Bool? = nil, compound: Bool? = nil,
                equipment: EquipmentShift? = nil) {
        self.more = more
        self.less = less
        self.unilateral = unilateral
        self.compound = compound
        self.equipment = equipment
    }

    public init(from base: ExerciseInfo, to alternative: ExerciseInfo) {
        more = alternative.primaryMuscles.filter { !base.primaryMuscles.contains($0) }
        less = base.primaryMuscles.filter { !alternative.primaryMuscles.contains($0) }
        unilateral = base.isUnilateral == alternative.isUnilateral ? nil : alternative.isUnilateral
        compound = base.isCompound == alternative.isCompound ? nil : alternative.isCompound
        equipment = Self.shift(from: base, to: alternative)
    }

    private static func shift(from base: ExerciseInfo, to alternative: ExerciseInfo) -> EquipmentShift? {
        let guided: Set<Equipment> = [.machine, .smithMachine]
        let free: Set<Equipment> = [.barbell, .ezBar, .dumbbell, .kettlebell]
        let (from, to) = (base.equipment, alternative.equipment)
        guard from != to else { return nil }
        if guided.contains(to), !guided.contains(from) { return .guided }
        if to == .cable { return .constantTension }
        if to == .dumbbell, alternative.region == .upper, [.barbell, .ezBar, .machine, .smithMachine].contains(from) {
            return .independentArms
        }
        if free.contains(to), guided.contains(from) || from == .cable { return .freeWeight }
        return nil
    }

    /// Mêmes muscles principaux : l'alternative change le matériel ou la trajectoire, pas la cible.
    public var sameTarget: Bool { more.isEmpty && less.isEmpty }
}
