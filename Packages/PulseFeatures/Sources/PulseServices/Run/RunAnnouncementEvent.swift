import Foundation
import PulseDomain

/// Ce que la course annonce à voix haute : un km passé, la moitié de l'objectif, l'objectif atteint, pour un fractionné guidé
/// chaque changement de bloc et sa fin, et une allure hors de la cible.
public enum RunAnnouncementEvent: Sendable, Equatable {
    case kilometer(Int, movingSeconds: Int, splitSeconds: Int)
    case halfTarget
    case targetReached
    /// Le fractionné entre dans `block` (« Effort 3 sur 8, 400 mètres ») ; `effortPace` : l'allure de l'effort qui vient de
    /// finir (s/km), s'il y en a un et que sa distance est connue.
    case intervalBlock(IntervalBlock, repetitions: Int, effortPace: Int?)
    /// Le dernier bloc du fractionné est terminé.
    case intervalsFinished(effortPace: Int?)
    /// L'allure sort de la cible (`RunPaceCoach`).
    case pace(RunPaceAlert)

    /// L'annonce du bloc où se trouve `progress` : le bloc en cours, ou la fin du fractionné.
    public static func interval(_ progress: IntervalProgress) -> RunAnnouncementEvent {
        guard let current = progress.current else { return .intervalsFinished(effortPace: progress.finishedEffortPace) }
        return .intervalBlock(current.block, repetitions: progress.repetitions, effortPace: progress.finishedEffortPace)
    }

    /// Les événements à dire quand la course passe de `previous` à `current` (progression d'objectif et km).
    /// Un km passé vient avant `halfTarget` et `targetReached`.
    public static func events(kilometer: Int?, splits: [RunSplit], movingSeconds: Double,
                              previousProgress: Double?, progress: Double?) -> [RunAnnouncementEvent] {
        var events: [RunAnnouncementEvent] = []
        if let kilometer, kilometer >= 1, splits.indices.contains(kilometer - 1) {
            events.append(.kilometer(
                kilometer, movingSeconds: Int(movingSeconds.rounded()), splitSeconds: Int(splits[kilometer - 1].seconds.rounded())))
        }
        if let previousProgress, let progress {
            if previousProgress < 0.5, progress >= 0.5 { events.append(.halfTarget) }
            if previousProgress < 1, progress >= 1 { events.append(.targetReached) }
        }
        return events
    }
}
