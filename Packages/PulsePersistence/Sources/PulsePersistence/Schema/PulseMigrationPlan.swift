import SwiftData

/// Migration plan: each schema version, and a lightweight stage between two successive versions.
public enum PulseMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [PulseSchemaV1.self, PulseSchemaV2.self, PulseSchemaV3.self, PulseSchemaV4.self, PulseSchemaV5.self, PulseSchemaV6.self,
         PulseSchemaV7.self, PulseSchemaV8.self, PulseSchemaV9.self, PulseSchemaV10.self,
         PulseSchemaV11.self, PulseSchemaV12.self, PulseSchemaV13.self, PulseSchemaV14.self,
         PulseSchemaV15.self, PulseSchemaV16.self, PulseSchemaV17.self, PulseSchemaV18.self,
         PulseSchemaV19.self, PulseSchemaV20.self, PulseSchemaV21.self, PulseSchemaV22.self,
         PulseSchemaV23.self]
    }
    /// The current schema version: the last of `schemas`, the one the app opens and the export announces.
    public static var currentSchema: any VersionedSchema.Type {
        schemas[schemas.count - 1]
    }
    public static var stages: [MigrationStage] {
        [.lightweight(fromVersion: PulseSchemaV1.self, toVersion: PulseSchemaV2.self),
         .lightweight(fromVersion: PulseSchemaV2.self, toVersion: PulseSchemaV3.self),
         .lightweight(fromVersion: PulseSchemaV3.self, toVersion: PulseSchemaV4.self),
         .lightweight(fromVersion: PulseSchemaV4.self, toVersion: PulseSchemaV5.self),
         .lightweight(fromVersion: PulseSchemaV5.self, toVersion: PulseSchemaV6.self),
         .lightweight(fromVersion: PulseSchemaV6.self, toVersion: PulseSchemaV7.self),
         .lightweight(fromVersion: PulseSchemaV7.self, toVersion: PulseSchemaV8.self),
         .lightweight(fromVersion: PulseSchemaV8.self, toVersion: PulseSchemaV9.self),
         .lightweight(fromVersion: PulseSchemaV9.self, toVersion: PulseSchemaV10.self),
         .lightweight(fromVersion: PulseSchemaV10.self, toVersion: PulseSchemaV11.self),
         .lightweight(fromVersion: PulseSchemaV11.self, toVersion: PulseSchemaV12.self),
         .lightweight(fromVersion: PulseSchemaV12.self, toVersion: PulseSchemaV13.self),
         .lightweight(fromVersion: PulseSchemaV13.self, toVersion: PulseSchemaV14.self),
         .lightweight(fromVersion: PulseSchemaV14.self, toVersion: PulseSchemaV15.self),
         .lightweight(fromVersion: PulseSchemaV15.self, toVersion: PulseSchemaV16.self),
         .lightweight(fromVersion: PulseSchemaV16.self, toVersion: PulseSchemaV17.self),
         .lightweight(fromVersion: PulseSchemaV17.self, toVersion: PulseSchemaV18.self),
         .lightweight(fromVersion: PulseSchemaV18.self, toVersion: PulseSchemaV19.self),
         .lightweight(fromVersion: PulseSchemaV19.self, toVersion: PulseSchemaV20.self),
         .lightweight(fromVersion: PulseSchemaV20.self, toVersion: PulseSchemaV21.self),
         .lightweight(fromVersion: PulseSchemaV21.self, toVersion: PulseSchemaV22.self),
         .lightweight(fromVersion: PulseSchemaV22.self, toVersion: PulseSchemaV23.self)]
    }
}
