import Foundation
import PulseDomain

/// What an alternative works differently from the starting exercise: the muscles that become primary, those that no longer
/// are, and the switch to one side at a time or to an isolation movement.
public struct ExerciseDifference: Sendable, Equatable {
    /// Primary muscles of the alternative that were not primary in the starting exercise.
    public var more: [Muscle]
    /// Primary muscles of the starting exercise that are no longer primary in the alternative.
    public var less: [Muscle]
    /// True when the alternative is done one side at a time and the starting exercise is not; false for the reverse; nil otherwise.
    public var unilateral: Bool?
    /// True when the alternative is compound and the starting exercise is not; false for the reverse; nil otherwise.
    public var compound: Bool?
    /// What the switch to other equipment changes; nil when the equipment does not change how the muscles work.
    public var equipment: EquipmentShift?

    /// The equipment change that is felt during the set.
    public enum EquipmentShift: Sendable, Equatable {
        /// To a machine or a guided bar: the path is fixed, less stabilization.
        case guided
        /// To a cable: tension stays from the start to the end of the movement.
        case constantTension
        /// To dumbbells for the upper body: each arm works alone, with more range of motion.
        case independentArms
        /// From a machine or a cable to free weights: more stabilizer muscles.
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

    /// Same primary muscles: the alternative changes the equipment or the path, not the target.
    public var sameTarget: Bool { more.isEmpty && less.isEmpty }
}
