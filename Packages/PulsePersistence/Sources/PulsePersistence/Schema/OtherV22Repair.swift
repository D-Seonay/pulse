import Foundation
import SwiftData

/// Migrates to V23 a `synced.store` written by the other V22 (`PulseSchemaV22Activities`), which `PulseMigrationPlan` does not
/// know: without it, SwiftData refuses the store and the app shows « Pulse n'arrive pas à ouvrir tes données » (30 December
/// 2026). It opens the two stores once, without CloudKit, with a plan of its own; the app's container then finds V23. A store
/// of any other version is left untouched.
enum OtherV22Repair {
    static func migrateIfNeeded(in directory: URL) {
        let synced = directory.appending(path: "synced.store")
        guard StoreVersionProbe.hasUnknownVersion(storeAt: synced),
              !StoreVersionProbe.hasUnknownVersion(storeAt: synced, schemas: [PulseSchemaV22Activities.self]) else { return }
        logger.notice("Store of the other V22: migrating it to V23")
        // The V23 models: the app's current ones until a V24 freezes them.
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PersistenceStack.syncedModels), url: synced, cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PersistenceStack.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        _ = logger.attempt("Cannot migrate the store of the other V22") {
            try ModelContainer(for: Schema(versionedSchema: PulseSchemaV23.self), migrationPlan: OtherV22MigrationPlan.self,
                               configurations: configurations)
        }
    }
}

/// The other V22, then V23: a lightweight stage adds the mixed circuit and the mixed draft.
enum OtherV22MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [PulseSchemaV22Activities.self, PulseSchemaV23.self]
    }

    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: PulseSchemaV22Activities.self, toVersion: PulseSchemaV23.self)]
    }
}
