import Foundation
@testable import PulsePersistence
import SwiftData
import Testing

/// The synced models of the current version follow the CloudKit rules (#211): otherwise the iCloud store no longer
/// opens on update, while the tests, which open it without CloudKit, pass.
@Test func syncedModelsFollowTheCloudKitRules() {
    #expect(CloudKitRules.violations(in: Schema(PersistenceStack.syncedModels)) == [])
}

/// The synced store of the latest version of the migration plan is the one the app opens: the current version
/// adds no synced model outside `PersistenceStack.syncedModels`.
@Test func theCurrentSchemaHoldsOnlyTheSyncedAndLocalModels() {
    let current = Set(Schema(versionedSchema: PulseMigrationPlan.currentSchema).entities.map(\.name))
    let synced = Set(Schema(PersistenceStack.syncedModels).entities.map(\.name))
    let local = Set(Schema(PersistenceStack.localModels).entities.map(\.name))
    #expect(current == synced.union(local))
    #expect(synced.isDisjoint(with: local))
}

@Test func theRulesSeeARequiredAttributeWithoutDefault() {
    #expect(CloudKitRules.violations(in: Schema([CloudKitProbeRequired.self]))
        == ["CloudKitProbeRequired.name : ni optionnel ni pourvu d'une valeur par défaut"])
}

@Test func theRulesSeeAUniqueAttribute() {
    // A unique attribute reads twice: on the attribute, and in its entity's constraints (where `#Unique` also lives).
    #expect(CloudKitRules.violations(in: Schema([CloudKitProbeUnique.self])) == [
        "CloudKitProbeUnique : contrainte d'unicité sur l'entité", "CloudKitProbeUnique.id : contrainte d'unicité"
    ])
}

@Test func theRulesSeeARelationshipThatIsRequiredWithoutInverseOrDenied() {
    #expect(CloudKitRules.violations(in: Schema([CloudKitProbeOwner.self, CloudKitProbeChild.self])) == [
        "CloudKitProbeOwner.children : relation non optionnelle",
        "CloudKitProbeOwner.children : relation sans inverse",
        "CloudKitProbeOwner.children : règle de suppression deny"
    ])
}

@Test func theRulesAcceptAConformingModel() {
    #expect(CloudKitRules.violations(in: Schema([CloudKitProbeParent.self, CloudKitProbeLeaf.self])) == [])
}

/// Local models keep their uniqueness constraints: the rule applies only to the synced store.
@Test func localModelsMayKeepUniqueAttributes() {
    #expect(CloudKitRules.violations(in: Schema(PersistenceStack.localModels)).contains { $0.contains("contrainte d'unicité") })
}
