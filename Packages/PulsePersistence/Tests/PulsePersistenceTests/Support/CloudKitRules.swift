import Foundation
import SwiftData

/// What CloudKit refuses in a synced store (`cloudKitDatabase: .private`): the container does not open, and the app
/// shows « stockage indisponible ». The tests open the store without CloudKit: these rules can only be checked here (#211).
enum CloudKitRules {
    /// One line per broken rule, sorted; empty when the schema can go to CloudKit.
    static func violations(in schema: Schema) -> [String] {
        var result: [String] = []
        for entity in schema.entities {
            for attribute in entity.attributes {
                let name = "\(entity.name).\(attribute.name)"
                if !attribute.isOptional && attribute.defaultValue == nil {
                    result.append("\(name): neither optional nor given a default value")
                }
                if attribute.isUnique {
                    result.append("\(name): uniqueness constraint")
                }
            }
            if !entity.uniquenessConstraints.isEmpty {
                result.append("\(entity.name): uniqueness constraint on the entity")
            }
            for relationship in entity.relationships {
                let name = "\(entity.name).\(relationship.name)"
                if !relationship.isOptional {
                    result.append("\(name): non-optional relationship")
                }
                if relationship.inverseName == nil && relationship.inverseKeyPath == nil {
                    result.append("\(name): relationship without an inverse")
                }
                if relationship.deleteRule == .deny {
                    result.append("\(name): deny delete rule")
                }
            }
        }
        return result.sorted()
    }
}

/// Test models that each break one rule: they prove that `CloudKitRules` sees them.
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
    /// Non-optional array, no inverse, deletion denied while children remain.
    @Relationship(deleteRule: .deny) var children: [CloudKitProbeChild] = []

    init() {}
}

@Model
final class CloudKitProbeChild {
    var id: UUID = UUID()

    init() {}
}

/// A compliant model: optional attributes or attributes with a default value, optional relationship with its inverse.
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
