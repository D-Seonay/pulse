import Foundation
import PulseDomain
import SwiftData

@ModelActor
public actor SwiftDataBodyMeasurementRepository: BodyMeasurementRepository {
    /// Merges the measurements entered by hand (synced store) and those from Apple Health (local store).
    public func measurements(from: Date, to: Date) throws -> [BodyMeasurement] {
        let synced = try modelContext.fetch(FetchDescriptor<StoredBodyMeasurement>(
            predicate: #Predicate { $0.deletedAt == nil && $0.date >= from && $0.date < to })).map { $0.toDomain() }
        let imported = try modelContext.fetch(FetchDescriptor<StoredImportedBodyMeasurement>(
            predicate: #Predicate { $0.deletedAt == nil && $0.date >= from && $0.date < to })).map { $0.toDomain() }
        return (synced + imported).sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
    }

    /// An Apple Health measurement (`source == .appleHealth`) goes to the local store, the others to the synced store.
    /// If the same measurement exists in the other store (source change), it is deleted there in the same `save()`.
    public func save(_ measurement: BodyMeasurement) throws {
        var stamped = measurement
        stamped.updatedAt = Date()
        let id = measurement.id
        if measurement.source == .appleHealth {
            if let other = try modelContext.first(StoredBodyMeasurement.self, where: #Predicate { $0.id == id }) {
                modelContext.delete(other)
            }
            let predicate: Predicate<StoredImportedBodyMeasurement> = #Predicate { $0.id == id && $0.deletedAt == nil }
            if let existing = try modelContext.first(StoredImportedBodyMeasurement.self, where: predicate) {
                existing.apply(stamped)
            } else {
                modelContext.insert(StoredImportedBodyMeasurement(stamped))
            }
        } else {
            if let other = try modelContext.first(StoredImportedBodyMeasurement.self, where: #Predicate { $0.id == id }) {
                modelContext.delete(other)
            }
            if let existing = try modelContext.first(StoredBodyMeasurement.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
                existing.apply(stamped)
            } else {
                modelContext.insert(StoredBodyMeasurement(stamped))
            }
        }
        try modelContext.saveOrRollback()
    }

    public func delete(id: UUID) throws {
        if let stored = try modelContext.first(StoredBodyMeasurement.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            stored.deletedAt = Date()
        } else if let imported = try modelContext.first(StoredImportedBodyMeasurement.self,
                                                        where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            imported.deletedAt = Date()
        } else {
            return
        }
        try modelContext.saveOrRollback()
    }
}
