import Foundation
import PulseDomain

/// D'où le récap tient la FC mesurée par la montre (spec V2c §5.7) : en mémoire, jamais dans la séance synchronisée. Le compte
/// rendu de la montre arrive quand l'iPhone termine la séance, donc parfois pendant que le récap est ouvert : le flux rend la
/// FC déjà connue, puis chaque nouvelle, sans minuterie.
public protocol WatchHeartRateSource: Sendable {
    func summaries(for sessionID: UUID) -> AsyncStream<WorkoutHeartRateSummary>
}
