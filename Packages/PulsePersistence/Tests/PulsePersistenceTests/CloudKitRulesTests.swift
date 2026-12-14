import Foundation
@testable import PulsePersistence
import SwiftData
import Testing

/// Les modèles synchronisés de la version courante respectent les règles de CloudKit (#211) : sinon le magasin iCloud ne
/// s'ouvre plus à la mise à jour, alors que les tests, qui l'ouvrent sans CloudKit, passent.
@Test func syncedModelsFollowTheCloudKitRules() {
    #expect(CloudKitRules.violations(in: Schema(PersistenceStack.syncedModels)) == [])
}

/// Le magasin synchronisé de la dernière version du plan de migration est bien celui que l'app ouvre : la version courante
/// n'ajoute aucun modèle synchronisé hors de `PersistenceStack.syncedModels`.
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
    // Un attribut unique se lit deux fois : sur l'attribut, et dans les contraintes de son entité (là où vit aussi `#Unique`).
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

/// Les modèles locaux, eux, gardent leurs contraintes d'unicité : la règle ne vaut que pour le magasin synchronisé.
@Test func localModelsMayKeepUniqueAttributes() {
    #expect(CloudKitRules.violations(in: Schema(PersistenceStack.localModels)).contains { $0.contains("contrainte d'unicité") })
}
