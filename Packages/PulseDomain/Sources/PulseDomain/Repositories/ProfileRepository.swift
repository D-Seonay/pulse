import Foundation

public protocol ProfileRepository: Sendable {
    /// The oldest non-deleted profile by `createdAt`, then by ascending `id.uuidString`, if there are several
    /// after a restore.
    func load() async throws -> UserProfile?
    /// Writes the whole profile, by its `id` (creation, onboarding draft, starter data). To change a few fields
    /// of an existing profile, use `update(_:)`, otherwise another write between the read and the save is lost.
    func save(_ profile: UserProfile) async throws
    /// Soft delete: the profile is no longer returned by `load()`.
    func delete(id: UUID) async throws
    /// Reads the profile from `load()`, applies `transform` to it and saves it, in one go: no other write comes in
    /// between the read and the save, so `transform` must only touch its own fields. Nothing is written if `transform`
    /// throws (it is rethrown) or leaves the profile unchanged. `nil` without a profile, nothing is then written.
    @discardableResult
    func update(_ transform: @Sendable (inout UserProfile) throws -> Void) async throws -> ProfileUpdate?
}

/// The profile before and after `ProfileRepository.update(_:)`. `after` is the profile as saved.
public struct ProfileUpdate: Sendable, Equatable {
    public var before: UserProfile
    public var after: UserProfile

    public init(before: UserProfile, after: UserProfile) {
        self.before = before
        self.after = after
    }

    /// False if `transform` changed nothing: nothing was written.
    public var didChange: Bool { before != after }
}
