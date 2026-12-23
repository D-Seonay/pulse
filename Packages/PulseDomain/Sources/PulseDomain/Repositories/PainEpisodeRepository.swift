import Foundation

/// Pains reported during the year (#245), synced.
public protocol PainEpisodeRepository: Sendable {
    /// All non-deleted episodes, from the most recent to the oldest (start of the pain).
    func episodes() async throws -> [PainEpisode]
    /// Adds the episode, or replaces the one with the same identifier.
    func save(_ episode: PainEpisode) async throws
    /// Deletes the episode; an unknown identifier does nothing.
    func delete(id: UUID) async throws
}
