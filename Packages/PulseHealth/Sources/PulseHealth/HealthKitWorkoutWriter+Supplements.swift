import Foundation
import HealthKit
import PulseDomain

/// Writing supplement intakes (spec M5 §6): one vitamin D, magnesium, caffeine or protein sample per intake,
/// with the intake identifier as metadata.
extension HealthKitWorkoutWriter: SupplementHealthWriting {
    /// The supplement types that Pulse writes.
    static var supplementTypes: Set<HKQuantityType> {
        Set(SupplementHealthType.allCases.map(quantityType))
    }

    static func quantityType(_ type: SupplementHealthType) -> HKQuantityType {
        switch type {
        case .vitaminD: HKQuantityType(.dietaryVitaminD)
        case .magnesium: HKQuantityType(.dietaryMagnesium)
        case .caffeine: HKQuantityType(.dietaryCaffeine)
        case .protein: HKQuantityType(.dietaryProtein)
        }
    }

    static func unit(_ type: SupplementHealthType) -> HKUnit {
        switch type {
        case .vitaminD: .gramUnit(with: .micro)
        case .magnesium, .caffeine: .gramUnit(with: .milli)
        case .protein: .gram()
        }
    }

    public func supplementWriteAccess() async -> HealthWriteAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        let statuses = Self.supplementTypes.map { store.authorizationStatus(for: $0) }
        if statuses.contains(.sharingAuthorized) { return .authorized }
        if statuses.contains(.notDetermined) { return .notDetermined }
        return .denied
    }

    public func requestSupplementWriteAccess() async -> HealthWriteAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        do {
            try await store.requestAuthorization(toShare: Self.supplementTypes, read: [])
        } catch {
            logger.failure("Demande d'écriture des compléments en échec", error)
        }
        return await supplementWriteAccess()
    }

    /// A sample already written for the same intake is returned instead of writing a second one (#216): the app killed between
    /// the write and the intake's « écrite » mark no longer doubles the dose on the next try.
    public func save(_ entry: SupplementHealthEntry) async throws -> UUID {
        if let existing = await savedSupplementSample(for: entry) { return existing }
        let sample = HKQuantitySample(type: Self.quantityType(entry.type),
                                      quantity: HKQuantity(unit: Self.unit(entry.type), doubleValue: entry.amount),
                                      start: entry.date, end: entry.date,
                                      metadata: [HKMetadataKeyExternalUUID: entry.intakeID.uuidString])
        try await store.save(sample)
        return sample.uuid
    }

    /// The sample Pulse already wrote for the intake, found by its external identifier; `nil` if the read fails or
    /// finds nothing.
    private func savedSupplementSample(for entry: SupplementHealthEntry) async -> UUID? {
        let ownSample = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [entry.intakeID.uuidString]),
            HKQuery.predicateForObjects(from: HKSource.default())
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.quantitySample(type: Self.quantityType(entry.type), predicate: ownSample)],
                                                 sortDescriptors: [], limit: 1)
        do {
            return try await descriptor.result(for: store).first?.uuid
        } catch {
            logger.failure("Lecture de la prise déjà écrite en échec", error)
            return nil
        }
    }

    public func deleteSupplementSample(id: UUID) async throws {
        let ownSample = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObject(with: id), HKQuery.predicateForObjects(from: HKSource.default())
        ])
        for type in Self.supplementTypes where store.authorizationStatus(for: type) == .sharingAuthorized {
            try await deleteObjects(of: type, matching: ownSample)
        }
    }

    /// The supplement samples written by Pulse, for the full deletion.
    func deleteAllSupplementSamples() async throws {
        let fromPulse = HKQuery.predicateForObjects(from: HKSource.default())
        for type in Self.supplementTypes where store.authorizationStatus(for: type) == .sharingAuthorized {
            try await deleteObjects(of: type, matching: fromPulse)
        }
    }
}
