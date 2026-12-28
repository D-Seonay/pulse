import Foundation
import PulseDomain
import PulseServices

/// A program repository whose writes throw on demand.
actor UnsavablePrograms: ProgramRepository {
    struct Failure: Error {}

    private let base: InMemoryProgramRepository
    private var fails = false

    init(base: InMemoryProgramRepository) {
        self.base = base
    }

    func setFails(_ value: Bool) {
        fails = value
    }

    func programs(includeArchived: Bool) async throws -> [Program] {
        try await base.programs(includeArchived: includeArchived)
    }

    func program(id: UUID) async throws -> Program? {
        try await base.program(id: id)
    }

    func save(_ program: Program) async throws {
        if fails { throw Failure() }
        try await base.save(program)
    }

    func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }
}
