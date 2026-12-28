import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

@Test func inMemoryContainerBuildsWithMigrationPlanAndBothConfigurations() throws {
    let container = try TestContainer.make()
    #expect(container.configurations.count == 2)
    #expect(PulseSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
    #expect(PulseSchemaV2.versionIdentifier == Schema.Version(2, 0, 0))
    #expect(PulseSchemaV3.versionIdentifier == Schema.Version(3, 0, 0))
    #expect(PulseSchemaV5.versionIdentifier == Schema.Version(5, 0, 0))
    #expect(PulseSchemaV6.versionIdentifier == Schema.Version(6, 0, 0))
    #expect(PulseSchemaV7.versionIdentifier == Schema.Version(7, 0, 0))
    #expect(PulseSchemaV8.versionIdentifier == Schema.Version(8, 0, 0))
    #expect(PulseSchemaV9.versionIdentifier == Schema.Version(9, 0, 0))
    #expect(PulseSchemaV10.versionIdentifier == Schema.Version(10, 0, 0))
    #expect(PulseSchemaV11.versionIdentifier == Schema.Version(11, 0, 0))
    #expect(PulseSchemaV12.versionIdentifier == Schema.Version(12, 0, 0))
    #expect(PulseSchemaV13.versionIdentifier == Schema.Version(13, 0, 0))
    #expect(PulseSchemaV14.versionIdentifier == Schema.Version(14, 0, 0))
    #expect(PulseSchemaV15.versionIdentifier == Schema.Version(15, 0, 0))
    #expect(PulseSchemaV16.versionIdentifier == Schema.Version(16, 0, 0))
    #expect(PulseSchemaV17.versionIdentifier == Schema.Version(17, 0, 0))
    #expect(PulseSchemaV18.versionIdentifier == Schema.Version(18, 0, 0))
    #expect(PulseSchemaV20.versionIdentifier == Schema.Version(20, 0, 0))
    #expect(PulseSchemaV21.versionIdentifier == Schema.Version(21, 0, 0))
    #expect(PulseSchemaV22.versionIdentifier == Schema.Version(22, 0, 0))
    #expect(PulseSchemaV23.versionIdentifier == Schema.Version(23, 0, 0))
    #expect(PulseMigrationPlan.schemas.count == 23 && PulseMigrationPlan.stages.count == 22)
    let context = ModelContext(container)
    context.insert(StoredProfile(UserProfile()))
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<StoredProfile>()) == 1)
}
