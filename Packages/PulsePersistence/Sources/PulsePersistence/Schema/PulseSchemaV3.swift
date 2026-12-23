import SwiftData

/// Third version (M4): per-exercise settings, per-set targets, exercise notes, timed sets,
/// load type of custom exercises, children's dates; all optional or with a default value (lightweight migration).
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV3: VersionedSchema {
    public static let versionIdentifier = Schema.Version(3, 0, 0)

    /// The frozen synced models of V4 (unchanged since V3) and the local list frozen in M8a: the three local models
    /// added in V4 are not part of it.
    public static var models: [any PersistentModel.Type] {
        PulseSchemaV4.syncedModels + [StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self]
    }
}
