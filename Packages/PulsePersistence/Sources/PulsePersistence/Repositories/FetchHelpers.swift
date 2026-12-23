import Foundation
import SwiftData

extension ModelContext {
    /// First record that satisfies the predicate, or nil.
    func first<T: PersistentModel>(_ type: T.Type, where predicate: Predicate<T>) throws -> T? {
        var descriptor = FetchDescriptor<T>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    /// Saves, or rolls back the pending changes if the save fails: a refused change does not stay in the context, where it would
    /// leave with the next save, long after the caller saw the failure (#216). The error always propagates: nothing is dropped
    /// silently. Each repository operation ends with its own save, so the context never carries the change of an operation
    /// already returned as successful.
    func saveOrRollback() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
