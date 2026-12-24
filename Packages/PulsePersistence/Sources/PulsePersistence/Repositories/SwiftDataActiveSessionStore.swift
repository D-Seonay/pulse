import Foundation
import PulseDomain
import SwiftData

/// A single slot: the session in progress.
@ModelActor
public actor SwiftDataActiveSessionStore: ActiveSessionStore {
    public func load() throws -> ActiveSessionSnapshot? {
        try modelContext.fetch(FetchDescriptor<StoredActiveSessionSnapshot>()).first?.toDomain()
    }

    public func save(_ snapshot: ActiveSessionSnapshot) throws {
        try modelContext.delete(model: StoredActiveSessionSnapshot.self)
        modelContext.insert(StoredActiveSessionSnapshot(snapshot))
        try modelContext.saveOrRollback()
    }

    public func clear() throws {
        try modelContext.delete(model: StoredActiveSessionSnapshot.self)
        try modelContext.saveOrRollback()
    }
}
