import Foundation
import PulseDomain
import SwiftData

@ModelActor
public actor SwiftDataProfileRepository: ProfileRepository {
    /// Sorted in memory: only ever one or two profiles, and the order by `id.uuidString` breaks ties between devices.
    public func load() throws -> UserProfile? {
        let stored = try modelContext.fetch(FetchDescriptor<StoredProfile>(predicate: #Predicate { $0.deletedAt == nil }))
        return stored.min { lhs, rhs in
            lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.id.uuidString < rhs.id.uuidString
        }?.toDomain()
    }

    public func save(_ profile: UserProfile) throws {
        try write(profile)
    }

    /// The whole body is synchronous on the actor: no other write comes between the read and the save.
    @discardableResult
    public func update(_ transform: @Sendable (inout UserProfile) throws -> Void) throws -> ProfileUpdate? {
        guard let before = try load() else { return nil }
        var after = before
        try transform(&after)
        guard after != before else { return ProfileUpdate(before: before, after: before) }
        return ProfileUpdate(before: before, after: try write(after))
    }

    public func delete(id: UUID) throws {
        guard let stored = try modelContext.first(StoredProfile.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) else {
            return
        }
        let now = Date()
        stored.deletedAt = now
        stored.updatedAt = now
        try modelContext.saveOrRollback()
    }

    /// Saves the profile with `updatedAt` set to the write time and returns it as saved.
    @discardableResult
    private func write(_ profile: UserProfile) throws -> UserProfile {
        var stamped = profile
        stamped.updatedAt = Date()
        let id = profile.id
        if let existing = try modelContext.first(StoredProfile.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            existing.apply(stamped)
        } else {
            modelContext.insert(StoredProfile(stamped))
        }
        try modelContext.saveOrRollback()
        return stamped
    }
}
