import Foundation

/// Moves to the local store the Apple Health values that older versions left in the synced store
/// (spec M8 §5.2). Called at launch and at each day change: iCloud can bring old rows back down at any time.
public protocol HealthDataRelocating: Sendable {
    /// Returns true if something was moved.
    func relocate() async throws -> Bool
}
