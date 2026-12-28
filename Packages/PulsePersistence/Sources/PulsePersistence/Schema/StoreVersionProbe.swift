import CoreData
import Foundation
import SwiftData

/// Recognizes a store that this build cannot open because none of its schema versions describes it: the store was written
/// by a newer build, or by a build with another schema under the same version number. SwiftData then refuses to open it, and
/// only that build reads it again. It happened on 28 December 2026 with two TestFlight builds from parallel branches: the app
/// says so instead of advising to free some space.
public enum StoreVersionProbe {
    /// True when the app's `synced` or `local` store exists and matches no version of the migration plan.
    public static func appStoreHasUnknownVersion() -> Bool {
        ["synced.store", "local.store"].contains { name in
            hasUnknownVersion(storeAt: PersistenceStack.storeFolder.appending(path: name))
        }
    }

    /// True when the store at `url` exists, its model hashes can be read, and no schema of `schemas` gives each of its
    /// entities the same hash. A store that is missing or unreadable is not called unknown: its failure has another cause.
    public static func hasUnknownVersion(storeAt url: URL,
                                         schemas: [any VersionedSchema.Type] = PulseMigrationPlan.schemas) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let metadata = logger.attempt("Store metadata unreadable", {
                  try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
              }),
              let stored = metadata[NSStoreModelVersionHashesKey] as? [String: Data], !stored.isEmpty else { return false }
        return !schemas.contains { describes(stored, $0) }
    }

    /// Each entity of the store has the same hash in the schema (a store file holds the entities of its configuration only).
    private static func describes(_ stored: [String: Data], _ schema: any VersionedSchema.Type) -> Bool {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: schema.models) else { return false }
        let hashes = model.entityVersionHashesByName
        return stored.allSatisfy { hashes[$0.key] == $0.value }
    }
}
