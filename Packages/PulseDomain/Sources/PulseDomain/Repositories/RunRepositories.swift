import Foundation

/// The track of finished runs, one per session.
public protocol RunTrackRepository: Sendable {
    func track(for sessionID: UUID) async throws -> RunTrack?
    /// Creates or replaces the track of the session.
    func save(_ track: RunTrack) async throws
    /// Deletes the track; does nothing if it does not exist.
    func delete(sessionID: UUID) async throws
}

/// The draft of the run in progress, only one at a time, kept outside the synced store.
public protocol RunDraftStore: Sendable {
    func load() async throws -> RunDraft?
    func save(_ draft: RunDraft) async throws
    func clear() async throws
}

/// The draft of the mixed day in progress, only one at a time, kept outside the synced store.
public protocol MixedDraftStore: Sendable {
    func load() async throws -> MixedDraft?
    func save(_ draft: MixedDraft) async throws
    func clear() async throws
}
