import SwiftData

/// Twenty-third version (activities): `StoredWorkoutSession` gains `activityType`, an optional string: the sport of a session of
/// kind `activity`; existing sessions read back without one. No uniqueness constraint (lightweight migration, CloudKit). Before
/// changing a shared model, freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV23: VersionedSchema {
    public static let versionIdentifier = Schema.Version(23, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
