import Foundation
import HealthKit
import PulseDomain

/// Real writing of sessions to Apple Health (spec M4 §19.5): a `traditionalStrengthTraining` workout, or the type of a logged
/// activity, with its estimated energy, and erasing everything Pulse wrote there (spec M2 §7.2). Supplement intakes are in the
/// `+Supplements` extension (spec M5 §6). `HKHealthStore` is thread-safe, hence `@unchecked Sendable`.
public final class HealthKitWorkoutWriter: WorkoutHealthWriting, HealthErasing, @unchecked Sendable {
    let store: HKHealthStore

    public init(store: HKHealthStore = HKHealthStore()) {
        self.store = store
    }

    /// The types Pulse writes: the workout and its active energy, and for a run its GPS distance and route.
    static var shared: Set<HKSampleType> {
        [HKWorkoutType.workoutType(), HKQuantityType(.activeEnergyBurned), HKSeriesType.workoutRoute(),
         HKQuantityType(.distanceWalkingRunning)]
    }

    // MARK: - WorkoutHealthWriting

    public func writeAccess() async -> HealthWriteAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        switch store.authorizationStatus(for: HKWorkoutType.workoutType()) {
        case .notDetermined: return .notDetermined
        case .sharingAuthorized: return .authorized
        case .sharingDenied: return .denied
        @unknown default: return .denied
        }
    }

    public func requestWriteAccess() async -> HealthWriteAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        // A refused or interrupted request prevents nothing: the state read back says what is allowed.
        do {
            try await store.requestAuthorization(toShare: Self.shared, read: [])
        } catch {
            logger.failure("Apple Health write request failed", error)
        }
        return await writeAccess()
    }

    /// A workout already written for the same session is returned instead of writing a second one (#216): the app killed between
    /// the write to Apple Health and saving its identifier in Pulse no longer leaves an orphan workout on the
    /// next try.
    public func save(_ entry: StrengthWorkoutEntry) async throws -> UUID {
        if let existing = await savedWorkout(for: entry.sessionID) { return existing }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = entry.activityType.map(HealthKitActivityType.workoutType(of:)) ?? .traditionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: entry.start)
        if let kcal = entry.energyKcal, kcal > 0 {
            let energy = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                          quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal),
                                          start: entry.start, end: entry.end)
            try await builder.addSamples([energy])
        }
        try await builder.addMetadata([HKMetadataKeyExternalUUID: entry.sessionID.uuidString])
        try await builder.endCollection(at: entry.end)
        guard let workout = try await builder.finishWorkout() else { throw WriteError.notSaved }
        return workout.uuid
    }

    /// The workout Pulse already wrote for the session `sessionID`, found by its external identifier, like
    /// `HealthKitRunRecorder`; `nil` if the read fails (locked iPhone) or finds nothing.
    private func savedWorkout(for sessionID: UUID) async -> UUID? {
        let ownWorkout = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [sessionID.uuidString]),
            HKQuery.predicateForObjects(from: HKSource.default())
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(ownWorkout)], sortDescriptors: [], limit: 1)
        do {
            return try await descriptor.result(for: store).first?.uuid
        } catch {
            logger.failure("Reading the session already written failed", error)
            return nil
        }
    }

    public func deleteWorkout(id: UUID) async throws {
        guard await writeAccess() == .authorized else { return }
        let ownWorkout = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObject(with: id), HKQuery.predicateForObjects(from: HKSource.default())
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(ownWorkout)], sortDescriptors: [])
        for workout in try await descriptor.result(for: store) {
            try await deleteObjects(of: HKQuantityType(.activeEnergyBurned), matching: HKQuery.predicateForObjects(from: workout))
            try await store.delete(workout)
        }
    }

    // MARK: - HealthErasing

    /// Deletes the workouts, energy, run distances and routes, and supplement intakes written by Pulse.
    /// Without write access to a type, Pulse could not have written anything to it.
    public func deleteAllSamplesWrittenByPulse() async throws {
        try await deleteAllSupplementSamples()
        guard await writeAccess() == .authorized else { return }
        let fromPulse = HKQuery.predicateForObjects(from: HKSource.default())
        let runTypes: [HKObjectType] = [HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning)]
        for type in runTypes where store.authorizationStatus(for: type) == .sharingAuthorized {
            try await deleteObjects(of: type, matching: fromPulse)
        }
        for type in [HKQuantityType(.activeEnergyBurned), HKWorkoutType.workoutType()] as [HKObjectType] {
            try await deleteObjects(of: type, matching: fromPulse)
        }
    }

    // MARK: - Internal

    enum WriteError: Error {
        case notSaved
    }

    func deleteObjects(of type: HKObjectType, matching predicate: NSPredicate) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            store.deleteObjects(of: type, predicate: predicate) { _, _, error in
                // Nothing to delete is not a failure.
                if let error, (error as? HKError)?.code != .errorNoData {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
