import Foundation
import PulseDomain

/// Ce que la voix dit quand l'allure sort de la cible : « Ralentis » sur une sortie facile ou longue, « Trop rapide » ou « Trop
/// lent » pendant un effort de fractionné. La fourchette est rappelée.
public enum RunPaceAlert: Sendable, Equatable {
    case slowDown(RunPaceRange)
    case tooFast(RunPaceRange)
    case tooSlow(RunPaceRange)
}

/// Ce que la course mesure de l'allure à un instant, pour la comparer à la cible.
public enum RunPaceReading: Sendable, Equatable {
    /// Une sortie tenue à allure régulière : l'allure glissante du km en cours (celle de l'écran), `nil` sans allure.
    case steady(pace: Int?)
    /// Un effort de fractionné : son rang dans les blocs, le temps passé dedans (s) et son allure depuis son début (`nil` sous
    /// 50 m).
    case effort(index: Int, elapsed: Double, pace: Int?)
    /// Rien à surveiller : échauffement, récupération, retour au calme, fractionné fini ou pas de distance.
    case idle
}

/// Décide quand annoncer une allure hors cible. Pur calcul sur le temps en mouvement, sans horloge :
/// - sortie facile ou longue : plus rapide que la borne rapide 60 s d'affilée ; plus lent n'est jamais annoncé ;
/// - effort de fractionné : au plus une annonce par effort, après ses 30 premières secondes, trop rapide ou trop lent ;
/// - jamais deux annonces d'allure à moins de 3 min d'écart.
/// Le service ne l'interroge que quand rien d'autre n'est à dire : l'annonce d'allure ne couvre ni un km ni un bloc.
public struct RunPaceCoach: Sendable, Equatable {
    /// Le temps d'affilée au-dessus de l'allure facile avant de dire « Ralentis » (s).
    public static let steadyDelay = 60.0
    /// Le temps laissé à un effort pour trouver son allure (s).
    public static let effortDelay = 30.0
    /// L'écart minimal entre deux annonces d'allure (s).
    public static let minimumGap = 180.0

    /// Le début de la série en cours d'allures trop rapides (temps en mouvement) ; `nil` dans la cible.
    public private(set) var fastSince: Double?
    /// La dernière annonce d'allure (temps en mouvement).
    public private(set) var lastAlertAt: Double?
    /// Le rang du dernier effort annoncé.
    public private(set) var alertedEffort: Int?

    public init() {}

    /// L'annonce due à `movingSeconds` pour la lecture donnée ; `nil` sinon. Une annonce faite est retenue.
    public mutating func alert(target: RunPaceTarget, reading: RunPaceReading, movingSeconds: Double) -> RunPaceAlert? {
        let range = target.range
        switch (target.kind, reading) {
        case (.steady, .steady(let pace)):
            guard let pace, range.isFaster(pace) else {
                fastSince = nil
                return nil
            }
            let since = fastSince ?? movingSeconds
            fastSince = since
            guard movingSeconds - since >= Self.steadyDelay, isQuiet(at: movingSeconds) else { return nil }
            lastAlertAt = movingSeconds
            fastSince = nil
            return .slowDown(range)
        case (.effort, .effort(let index, let elapsed, let pace)):
            guard alertedEffort != index, elapsed >= Self.effortDelay, let pace, isQuiet(at: movingSeconds) else { return nil }
            let alert: RunPaceAlert? = range.isFaster(pace) ? .tooFast(range) : range.isSlower(pace) ? .tooSlow(range) : nil
            if alert != nil {
                alertedEffort = index
                lastAlertAt = movingSeconds
            }
            return alert
        default:
            fastSince = nil
            return nil
        }
    }

    /// Une pause coupe la série d'allures trop rapides : elle repart de zéro à la reprise.
    public mutating func pause() {
        fastSince = nil
    }

    private func isQuiet(at movingSeconds: Double) -> Bool {
        lastAlertAt.map { movingSeconds - $0 >= Self.minimumGap } ?? true
    }
}
