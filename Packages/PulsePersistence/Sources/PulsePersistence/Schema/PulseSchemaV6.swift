import Foundation
import SwiftData

/// Sixth version (V2b, photos): the synced session photo `StoredSessionPhoto`; no existing model changes
/// (lightweight migration). Body photos have no model: they live in protected files, outside SwiftData.
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV6: VersionedSchema {
    public static let versionIdentifier = Schema.Version(6, 0, 0)

    /// The 8 local models, frozen in V7: `StoredRecoveryReading`, which gains the stage minutes in V7, by its frozen copy.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        PulseSchemaV8.StoredRunDraft.self, StoredRunHealthSummary.self
    ]

    public static var models: [any PersistentModel.Type] {
        PulseSchemaV7.syncedModels + localModels
    }
}

extension PulseSchemaV6 {
    /// Frozen copy of `StoredRecoveryReading` in V6: do not modify.
    @Model
    public final class StoredRecoveryReading {
        @Attribute(.unique) public var day: Date = Date()
        public var sdnnMs: Double?
        public var sdnnBaselineMs: Double?
        public var restingHeartRate: Double?
        public var restingHeartRateBaseline: Double?
        public var asleepMinutes: Int?
        public var deepMinutes: Int?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()

        public init() {}
    }
}
