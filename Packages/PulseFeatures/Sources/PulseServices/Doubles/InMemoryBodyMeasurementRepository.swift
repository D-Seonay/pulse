import Foundation
import PulseDomain

/// In-memory measurement repository, same semantics as the SwiftData repository: `delete` is a soft delete.
public actor InMemoryBodyMeasurementRepository: BodyMeasurementRepository {
    private var stored: [UUID: BodyMeasurement] = [:]
    private var deletedIDs: Set<UUID> = []

    public init(_ measurements: [BodyMeasurement] = []) {
        for measurement in measurements {
            stored[measurement.id] = measurement
        }
    }

    public func measurements(from: Date, to: Date) async throws -> [BodyMeasurement] {
        stored.values
            .filter { !deletedIDs.contains($0.id) && $0.date >= from && $0.date < to }
            .sorted { lhs, rhs in lhs.date != rhs.date ? lhs.date < rhs.date : lhs.createdAt < rhs.createdAt }
    }

    public func save(_ measurement: BodyMeasurement) async throws {
        deletedIDs.remove(measurement.id)
        stored[measurement.id] = measurement
    }

    /// Soft delete: the measurement stays stored but is no longer returned.
    public func delete(id: UUID) async throws {
        if stored[id] != nil {
            deletedIDs.insert(id)
        }
    }
}
