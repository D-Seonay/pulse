/// Muscle group, aligned with the regions of the muscle map (spec M2 §4.1).
public enum Muscle: String, Sendable, Codable, CaseIterable {
    case chest
    case frontDelts
    case sideDelts
    case rearDelts
    case traps
    case lats
    case upperBack
    case lowerBack
    case biceps
    case triceps
    case forearms
    case abs
    case obliques
    case quads
    case hamstrings
    case glutes
    case adductors
    case abductors
    case calves
    case hipFlexors
}

/// An exercise's equipment.
public enum Equipment: String, Sendable, Codable, CaseIterable {
    case barbell
    case ezBar
    case dumbbell
    case kettlebell
    case medicineBall
    case machine
    case cable
    case smithMachine
    case band
    case bodyweight
}

/// Movement pattern: used for replacement and alternatives (spec V1 §5.5).
public enum MovementPattern: String, Sendable, Codable, CaseIterable {
    case horizontalPush
    case chestFly
    case verticalPush
    case shoulderIsolation
    case verticalPull
    case horizontalPull
    case elbowFlexion
    case elbowExtension
    case forearm
    case squat
    case lunge
    case hinge
    case kneeFlexion
    case kneeExtension
    case hipAbduction
    case hipAdduction
    case calfRaise
    case coreFlexion
    case coreStability
    /// Cardio machines (treadmill, rower, bike…): a set is timed, carries no load and does not progress automatically.
    case cardio
    /// Hyrox stations other than the cardio machines (sled, farmer's carry, burpees, wall balls).
    case conditioning
}

public extension MovementPattern {
    /// True for cardio machines: the set is logged as a duration, with no load column and no automatic progression.
    var isCardio: Bool { self == .cardio }
}

/// Upper body, lower body or core: sets the default progression increment.
public enum BodyRegion: String, Sendable, Codable, CaseIterable {
    case upper
    case lower
    case core
}

/// What the entered weight stands for: external load, weight added to bodyweight, or assistance.
public enum LoadKind: String, Sendable, Codable, CaseIterable {
    case external
    case bodyweight
    case assisted
}
