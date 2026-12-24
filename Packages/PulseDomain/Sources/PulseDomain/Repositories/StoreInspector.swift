public enum CloudAccountStatus: String, Sendable, Equatable {
    case available
    case noAccount
    case restricted
    case unknown
}

/// State of the store for the debug screen (spec M2 §8).
public protocol StoreInspector: Sendable {
    /// Non-deleted records per table.
    func counts() async throws -> [StoreTable: Int]
    func cloudAccountStatus() async -> CloudAccountStatus
}
