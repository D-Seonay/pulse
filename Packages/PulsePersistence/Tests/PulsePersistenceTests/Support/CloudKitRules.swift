import Foundation
import SwiftData

/// Ce que CloudKit refuse dans un magasin synchronisé (`cloudKitDatabase: .private`) : le conteneur ne s'ouvre pas, et l'app
/// affiche « stockage indisponible ». Les tests ouvrent le magasin sans CloudKit : ces règles ne se vérifient qu'ici (#211).
enum CloudKitRules {
    /// Une ligne par règle enfreinte, triées ; vide quand le schéma peut partir dans CloudKit.
    static func violations(in schema: Schema) -> [String] {
        var result: [String] = []
        for entity in schema.entities {
            for attribute in entity.attributes {
                let name = "\(entity.name).\(attribute.name)"
                if !attribute.isOptional && attribute.defaultValue == nil {
                    result.append("\(name) : ni optionnel ni pourvu d'une valeur par défaut")
                }
                if attribute.isUnique {
                    result.append("\(name) : contrainte d'unicité")
                }
            }
            if !entity.uniquenessConstraints.isEmpty {
                result.append("\(entity.name) : contrainte d'unicité sur l'entité")
            }
            for relationship in entity.relationships {
                let name = "\(entity.name).\(relationship.name)"
                if !relationship.isOptional {
                    result.append("\(name) : relation non optionnelle")
                }
                if relationship.inverseName == nil && relationship.inverseKeyPath == nil {
                    result.append("\(name) : relation sans inverse")
                }
                if relationship.deleteRule == .deny {
                    result.append("\(name) : règle de suppression deny")
                }
            }
        }
        return result.sorted()
    }
}

/// Modèles de test qui enfreignent chacun une règle : ils prouvent que `CloudKitRules` les voit.
@Model
final class CloudKitProbeRequired {
    var name: String

    init(name: String) {
        self.name = name
    }
}

@Model
final class CloudKitProbeUnique {
    @Attribute(.unique) var id: UUID = UUID()

    init() {}
}

@Model
final class CloudKitProbeOwner {
    var id: UUID = UUID()
    /// Tableau non optionnel, sans inverse, suppression refusée tant qu'il reste des enfants.
    @Relationship(deleteRule: .deny) var children: [CloudKitProbeChild] = []

    init() {}
}

@Model
final class CloudKitProbeChild {
    var id: UUID = UUID()

    init() {}
}

/// Un modèle conforme : attributs optionnels ou avec valeur par défaut, relation optionnelle avec son inverse.
@Model
final class CloudKitProbeParent {
    var id: UUID = UUID()
    var note: String?
    @Relationship(deleteRule: .cascade, inverse: \CloudKitProbeLeaf.parent) var leaves: [CloudKitProbeLeaf]? = []

    init() {}
}

@Model
final class CloudKitProbeLeaf {
    var id: UUID = UUID()
    var parent: CloudKitProbeParent?

    init() {}
}
