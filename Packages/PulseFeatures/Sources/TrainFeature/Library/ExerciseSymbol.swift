import PulseDomain

public extension MovementPattern {
    /// Le symbole SF d'un exercice, choisi d'après son mouvement : un rowing ne ressemble plus à un curl.
    var symbolName: String {
        switch self {
        case .horizontalPush: "figure.strengthtraining.traditional"
        case .chestFly: "figure.arms.open"
        case .verticalPush: "figure.cross.training"
        case .shoulderIsolation: "figure.wave"
        case .verticalPull: "figure.climbing"
        case .horizontalPull: "figure.rower"
        case .elbowFlexion: "dumbbell.fill"
        case .elbowExtension: "figure.boxing"
        case .forearm: "hand.raised.fill"
        case .squat: "figure.strengthtraining.functional"
        case .lunge: "figure.step.training"
        case .hinge: "figure.cooldown"
        case .kneeFlexion: "figure.flexibility"
        case .kneeExtension: "figure.kickboxing"
        case .hipAbduction: "figure.barre"
        case .hipAdduction: "figure.pilates"
        case .calfRaise: "figure.stairs"
        case .coreFlexion: "figure.core.training"
        case .coreStability: "figure.yoga"
        case .cardio: "figure.mixed.cardio"
        case .conditioning: "figure.highintensity.intervaltraining"
        }
    }
}
