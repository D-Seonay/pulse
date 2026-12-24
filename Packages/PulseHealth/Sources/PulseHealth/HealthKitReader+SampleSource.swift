import Foundation
import HealthKit
import PulseDomain

/// Apple Health reading as seen by the engine and the features. No value read is logged.
extension HealthKitReader: HealthSampleSource, HealthWorkoutSource, HealthBodySource {
    public func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [], read: HealthKitTypes.read)
    }

    /// One anchored query per signal. A missing or unreadable anchor gives a full read of the samples after `start`.
    public func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        let queryAnchor = anchor.flatMap(Self.decodedAnchor)
        let dates = HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        switch signal {
        case .sdnn:
            return try await quantityChanges(of: signal.kind, .heartRateVariabilitySDNN, unit: .secondUnit(with: .milli),
                                             anchor: queryAnchor, dates: dates)
        case .restingHeartRate:
            return try await quantityChanges(of: signal.kind, .restingHeartRate, unit: Self.beatsPerMinute,
                                             anchor: queryAnchor, dates: dates)
        case .heartRate:
            return try await quantityChanges(of: signal.kind, .heartRate, unit: Self.beatsPerMinute,
                                             anchor: queryAnchor, dates: dates)
        case .sleep:
            return try await sleepChanges(anchor: queryAnchor, dates: dates)
        }
    }

    /// Each hint is read separately: a refusal or missing data only leaves that field empty.
    public func profileHints() async throws -> HealthProfileHints {
        HealthProfileHints(
            sex: biologicalSex(),
            birthDate: birthDate(),
            heightCm: await latestQuantity(.height, unit: .meterUnit(with: .centi)),
            weightKg: await latestQuantity(.bodyMass, unit: .gramUnit(with: .kilo))
        )
    }

    private func biologicalSex() -> Sex? {
        guard let sex = logger.attempt("Lecture du sexe en échec", { try store.biologicalSex().biologicalSex }) else { return nil }
        switch sex {
        case .female: return .female
        case .male: return .male
        case .other: return .unspecified
        case .notSet: return nil
        @unknown default: return nil
        }
    }

    private func birthDate() -> Date? {
        guard let components = logger.attempt("Lecture de la date de naissance en échec", { try store.dateOfBirthComponents() }) else {
            return nil
        }
        return (components.calendar ?? Calendar(identifier: .gregorian)).date(from: components)
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        do {
            return try await descriptor.result(for: store).first?.quantity.doubleValue(for: unit)
        } catch {
            logger.failure("Lecture de la dernière mesure en échec", error)
            return nil
        }
    }

    // MARK: - Anchored reads

    /// A quantity sample is dated by its end, as in the period reads of `HealthReading`.
    private func quantityChanges(of kind: HealthSampleKind, _ identifier: HKQuantityTypeIdentifier, unit: HKUnit, scale: Double = 1,
                                 anchor: HKQueryAnchor?, dates: NSPredicate) async throws -> HealthSampleChanges {
        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: dates)], anchor: anchor)
        let result = try await descriptor.result(for: store)
        let added = result.addedSamples.map { sample in
            CachedHealthSample(
                kind: kind, start: sample.endDate, end: sample.endDate, value: sample.quantity.doubleValue(for: unit) * scale,
                healthKitUUID: sample.uuid.uuidString, sourceBundleID: sample.sourceRevision.source.bundleIdentifier,
                fetchedAt: sample.endDate)
        }
        return try Self.changes(of: kind, added: added, deleted: result.deletedObjects, newAnchor: result.newAnchor,
                                isFullRead: anchor == nil)
    }

    private func sleepChanges(anchor: HKQueryAnchor?, dates: NSPredicate) async throws -> HealthSampleChanges {
        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: dates)], anchor: anchor)
        let result = try await descriptor.result(for: store)
        let added = result.addedSamples.compactMap { sample -> CachedHealthSample? in
            guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value), let stage = Self.stage(for: value) else { return nil }
            return CachedHealthSample(
                kind: .sleep, start: sample.startDate, end: sample.endDate, sleepStage: stage,
                healthKitUUID: sample.uuid.uuidString, sourceBundleID: sample.sourceRevision.source.bundleIdentifier,
                fetchedAt: sample.endDate)
        }
        return try Self.changes(of: .sleep, added: added, deleted: result.deletedObjects, newAnchor: result.newAnchor,
                                isFullRead: anchor == nil)
    }

    private static func changes(of kind: HealthSampleKind, added: [CachedHealthSample], deleted: [HKDeletedObject],
                                newAnchor: HKQueryAnchor, isFullRead: Bool) throws -> HealthSampleChanges {
        HealthSampleChanges(
            kind: kind, added: added, deletedHealthKitUUIDs: deleted.map { $0.uuid.uuidString },
            anchor: try NSKeyedArchiver.archivedData(withRootObject: newAnchor, requiringSecureCoding: true), isFullRead: isFullRead)
    }

    // MARK: - Workouts

    /// Runs and rides started after `start` (spec M6 §3). The distance is the discipline's, the average heart rate
    /// the one Apple Health tied to the workout: a third-party watch may provide none.
    public func workoutChanges(of signal: WorkoutSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        let queryAnchor = anchor.flatMap(Self.decodedAnchor)
        let activity: HKWorkoutActivityType = signal == .run ? .running : .cycling
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: activity),
            HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        ])
        let descriptor = HKAnchoredObjectQueryDescriptor(predicates: [.workout(predicate)], anchor: queryAnchor)
        let result = try await descriptor.result(for: store)
        let distanceType = HKQuantityType(signal == .run ? .distanceWalkingRunning : .distanceCycling)
        let added = result.addedSamples.map { workout in
            CachedHealthSample(
                kind: signal.kind, start: workout.startDate, end: workout.endDate,
                distanceMeters: workout.statistics(for: distanceType)?.sumQuantity()?.doubleValue(for: .meter()),
                averageHeartRate: workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?
                    .doubleValue(for: Self.beatsPerMinute),
                durationMinutes: workout.duration / 60, healthKitUUID: workout.uuid.uuidString,
                sourceBundleID: workout.sourceRevision.source.bundleIdentifier, fetchedAt: workout.endDate)
        }
        return try Self.changes(of: signal.kind, added: added, deleted: result.deletedObjects, newAnchor: result.newAnchor,
                                isFullRead: queryAnchor == nil)
    }

    /// Workouts other than run and ride started after `start`, from all apps, Pulse included: its own are filtered out
    /// when the cache is read. The family goes in `value`.
    public func otherWorkoutChanges(since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        let queryAnchor = anchor.flatMap(Self.decodedAnchor)
        let sessions = HealthKitWorkoutFamily.sessionTypes.map { HKQuery.predicateForWorkouts(with: $0) }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            NSCompoundPredicate(notPredicateWithSubpredicate: NSCompoundPredicate(orPredicateWithSubpredicates: sessions)),
            HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        ])
        let descriptor = HKAnchoredObjectQueryDescriptor(predicates: [.workout(predicate)], anchor: queryAnchor)
        let result = try await descriptor.result(for: store)
        let added = result.addedSamples.map { workout in
            CachedHealthSample(
                kind: .otherWorkout, start: workout.startDate, end: workout.endDate,
                value: Double(HealthKitWorkoutFamily.family(of: workout.workoutActivityType).rawValue),
                averageHeartRate: workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?
                    .doubleValue(for: Self.beatsPerMinute),
                durationMinutes: workout.duration / 60, healthKitUUID: workout.uuid.uuidString,
                sourceBundleID: workout.sourceRevision.source.bundleIdentifier, fetchedAt: workout.endDate)
        }
        return try Self.changes(of: .otherWorkout, added: added, deleted: result.deletedObjects, newAnchor: result.newAnchor,
                                isFullRead: queryAnchor == nil)
    }

    // MARK: - Weight and body fat

    /// Weight in kilograms and body fat as a 0…100 percentage (HealthKit returns a fraction), through the same anchored
    /// query as the nights (spec M7 §14).
    public func bodyChanges(of signal: BodySignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        let dates = HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        switch signal {
        case .bodyMass:
            return try await quantityChanges(of: signal.kind, .bodyMass, unit: .gramUnit(with: .kilo),
                                             anchor: anchor.flatMap(Self.decodedAnchor), dates: dates)
        case .bodyFat:
            return try await quantityChanges(of: signal.kind, .bodyFatPercentage, unit: .percent(), scale: 100,
                                             anchor: anchor.flatMap(Self.decodedAnchor), dates: dates)
        }
    }

    /// An unreadable anchor is the same as a missing one: the read starts again from zero.
    private static func decodedAnchor(_ data: Data) -> HKQueryAnchor? {
        let anchor = logger.attempt("Ancre Apple Santé illisible") {
            try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
        }
        return anchor ?? nil
    }
}
