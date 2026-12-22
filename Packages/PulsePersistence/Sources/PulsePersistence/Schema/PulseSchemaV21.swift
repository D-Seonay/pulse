import SwiftData

/// Twenty-first version (training breaks): `StoredProfile` gains `trainingBreaks`, an optional JSON list: a profile from before
/// reads back without any break. No uniqueness constraint (lightweight migration, CloudKit). Before changing a shared model,
/// freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV21: VersionedSchema {
    public static let versionIdentifier = Schema.Version(21, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
