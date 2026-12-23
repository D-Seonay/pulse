import Foundation

/// The result of an anchored Apple Health read: additions, deletions and new anchor of a sample type.
public struct HealthSampleChanges: Sendable, Equatable {
    public var kind: HealthSampleKind
    public var added: [CachedHealthSample]
    public var deletedHealthKitUUIDs: [String]
    public var anchor: Data
    /// True when the read starts from scratch: the type's cache is then replaced entirely.
    public var isFullRead: Bool

    public init(kind: HealthSampleKind, added: [CachedHealthSample], deletedHealthKitUUIDs: [String], anchor: Data, isFullRead: Bool) {
        self.kind = kind
        self.added = added
        self.deletedHealthKitUUIDs = deletedHealthKitUUIDs
        self.anchor = anchor
        self.isFullRead = isFullRead
    }
}
