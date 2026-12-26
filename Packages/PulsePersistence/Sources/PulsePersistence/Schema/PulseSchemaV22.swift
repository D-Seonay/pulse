import SwiftData

/// Twenty-second version (Hyrox mixed day): `StoredRoutineDay` gains `mixedCircuit`, optional JSON data: a day from before reads
/// back without a circuit. The local model `StoredMixedDraft` keeps the mixed day in progress. No uniqueness constraint on the
/// synced side (lightweight migration, CloudKit). Before changing a shared model, freeze its copy in the previous version and add
/// a version: the fingerprint test fails otherwise.
public enum PulseSchemaV22: VersionedSchema {
    public static let versionIdentifier = Schema.Version(22, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
