import Foundation

public protocol ProgramRepository: Sendable {
    func programs(includeArchived: Bool) async throws -> [Program]
    func program(id: UUID) async throws -> Program?
    /// Saves the whole program; days and exercises that are absent are soft deleted.
    func save(_ program: Program) async throws
    func delete(id: UUID) async throws
}
