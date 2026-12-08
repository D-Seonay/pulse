import Foundation

/// Les douleurs signalées en cours d'année (#245), synchronisées.
public protocol PainEpisodeRepository: Sendable {
    /// Tous les épisodes non supprimés, du plus récent au plus ancien (début de la douleur).
    func episodes() async throws -> [PainEpisode]
    /// Ajoute l'épisode, ou remplace celui du même identifiant.
    func save(_ episode: PainEpisode) async throws
    /// Supprime l'épisode ; un identifiant inconnu ne fait rien.
    func delete(id: UUID) async throws
}
