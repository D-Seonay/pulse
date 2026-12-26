import PulseDomain

/// The 30 regions of the MuscleMap figures, named like the `--mm-<nom>` variables of `design/maquette.html`.
public enum MuscleMapRegion: String, CaseIterable, Sendable {
    case abs
    case adductors
    case biceps
    case calves
    case chest
    case deltoids
    case forearm
    case frontDeltoid
    case gluteal
    case hamstring
    case hipFlexors
    case innerQuad
    case lowerAbs
    case lowerBack
    case lowerChest
    case lowerTrapezius
    case obliques
    case outerQuad
    case quadriceps
    case rearDeltoid
    case rhomboids
    case rotatorCuff
    case serratus
    case tibialis
    case trapezius
    case triceps
    case upperAbs
    case upperBack
    case upperChest
    case upperTrapezius

    /// True for regions whose fallback is `transparent` in the mockup: drawn only when they are lit.
    public var isOverlay: Bool {
        switch self {
        case .frontDeltoid, .hipFlexors, .innerQuad, .lowerAbs, .lowerChest, .lowerTrapezius, .outerQuad,
             .rearDeltoid, .rhomboids, .serratus, .upperAbs, .upperChest, .upperTrapezius:
            true
        default:
            false
        }
    }
}

public extension Muscle {
    /// The map regions that this muscle lights up (spec M3 §6.3).
    var mapRegions: [MuscleMapRegion] {
        switch self {
        case .chest: [.chest]
        case .frontDelts: [.frontDeltoid]
        case .sideDelts: [.deltoids]
        case .rearDelts: [.rearDeltoid]
        case .traps: [.trapezius]
        case .lats, .upperBack: [.upperBack]
        case .lowerBack: [.lowerBack]
        case .biceps: [.biceps]
        case .triceps: [.triceps]
        case .forearms: [.forearm]
        case .abs: [.abs]
        case .obliques: [.obliques]
        case .quads: [.quadriceps]
        case .hamstrings: [.hamstring]
        case .glutes, .abductors: [.gluteal]
        case .adductors: [.adductors]
        case .calves: [.calves]
        case .hipFlexors: [.hipFlexors]
        }
    }
}
