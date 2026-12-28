// The HealthKit workout session does not exist on the Mac: this file only compiles for the iPhone, which lets the
// package tests run on macOS (issue #217). The recording kind below is plain HealthKit enums, so it exists on both.
import HealthKit

/// What a `HealthKitRunRecorder` records: the GPS run (outdoor) or a session timed with no GPS (indoor cross-training).
public enum WorkoutRecordingKind: Sendable {
    case outdoorRun
    case indoorCrossTraining

    public var activityType: HKWorkoutActivityType {
        switch self {
        case .outdoorRun: .running
        case .indoorCrossTraining: .crossTraining
        }
    }

    public var locationType: HKWorkoutSessionLocationType {
        switch self {
        case .outdoorRun: .outdoor
        case .indoorCrossTraining: .indoor
        }
    }
}

#if os(iOS)
import CoreLocation
import Foundation
import HealthKit
import os
import PulseDomain

/// The HealthKit session of a run (spec V2a): an outdoor run `HKWorkoutSession` and its live builder, which
/// delivers the heart rate. The pedometer distance is not collected: only Pulse's filtered GPS distance reaches Health, with
/// the route. `HKHealthStore`, the session and the builders are thread-safe; the mutable state is guarded by a lock, hence
/// `@unchecked Sendable`.
public final class HealthKitRunRecorder: NSObject, RunWorkoutRecording, @unchecked Sendable {
    let store: HKHealthStore
    private let lock = NSLock()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var heartRates: AsyncStream<Double>.Continuation?
    /// The recovery in progress after a crash: `AppDelegate` and the recovery offer share it, for a single HealthKit call.
    private var recovery: Task<Bool, Never>?
    private let kind: WorkoutRecordingKind

    public init(store: HKHealthStore = HKHealthStore(), kind: WorkoutRecordingKind = .outdoorRun) {
        self.store = store
        self.kind = kind
    }

    /// The types a run writes: with no answer for one of them, the request has to be made again.
    static var runTypes: [HKSampleType] {
        [HKWorkoutType.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning)]
    }

    // MARK: - Authorization

    public func writeAccess() async -> HealthWriteAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        // An app that already wrote its sessions never requested the route or the distance: the request is made again.
        if Self.runTypes.contains(where: { store.authorizationStatus(for: $0) == .notDetermined }) { return .notDetermined }
        return store.authorizationStatus(for: HKWorkoutType.workoutType()) == .sharingAuthorized ? .authorized : .denied
    }

    public func requestWriteAccess() async -> HealthWriteAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        // A refused or interrupted request prevents nothing: the state read back says what is allowed.
        do {
            try await store.requestAuthorization(toShare: HealthKitWorkoutWriter.shared, read: [])
        } catch {
            logger.failure("Write request for the run failed", error)
        }
        return await writeAccess()
    }

    // MARK: - Live session

    public func start(sessionID: UUID, at date: Date) async throws -> AsyncStream<Double> {
        await discard()
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = kind.activityType
        configuration.locationType = kind.locationType
        let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
        let builder = session.associatedWorkoutBuilder()
        attach(session, builder: builder)
        let (stream, continuation) = AsyncStream.makeStream(of: Double.self)
        lock.withLock {
            self.session = session
            self.builder = builder
            heartRates = continuation
        }
        session.prepare()
        session.startActivity(with: date)
        do {
            try await builder.beginCollection(at: date)
        } catch {
            await discard()
            throw error
        }
        return stream
    }

    public func pause(at date: Date) async {
        lock.withLock { session }?.pause()
    }

    public func resume(at date: Date) async {
        lock.withLock { session }?.resume()
    }

    /// Adds the GPS distance and the run identifier, ends the session, then writes the route. A failure still ends
    /// the session: it never runs without a run.
    ///
    /// With no workout and no error (locked iPhone), HealthKit keeps the workout and writes it on unlock: it is not
    /// thrown away, and `RunWorkoutWriteDeferred` stops the fallback from writing it a second time. The route is then lost.
    public func finish(_ entry: RunWorkoutEntry) async throws -> UUID? {
        guard let (session, builder) = takeLiveSession() else { return nil }
        let finished: HKWorkout?
        do {
            if let distance = distanceSample(entry) { try await builder.addSamples([distance]) }
            try await builder.addMetadata([HKMetadataKeyExternalUUID: entry.sessionID.uuidString])
            session.end()
            try await builder.endCollection(at: entry.end)
            finished = try await builder.finishWorkout()
        } catch {
            session.end()
            builder.discardWorkout()
            throw error
        }
        guard let workout = finished else { throw RunWorkoutWriteDeferred() }
        await saveRoute(entry.route, for: workout)
        return workout.uuid
    }

    /// The interrupted run, with no live session: the same workout, with its pauses as events. A workout already
    /// written for the same run (end left to HealthKit then written on unlock) is returned instead of writing a second one.
    public func save(_ entry: RunWorkoutEntry) async throws -> UUID {
        if let existing = await savedWorkout(for: entry.sessionID) { return existing }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = kind.activityType
        configuration.locationType = kind.locationType
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: entry.start)
        let events = Self.pauseEvents(entry)
        if !events.isEmpty { try await builder.addWorkoutEvents(events) }
        if let distance = distanceSample(entry) { try await builder.addSamples([distance]) }
        try await builder.addMetadata([HKMetadataKeyExternalUUID: entry.sessionID.uuidString])
        try await builder.endCollection(at: entry.end)
        guard let workout = try await builder.finishWorkout() else { throw RunWorkoutWriteDeferred() }
        await saveRoute(entry.route, for: workout)
        return workout.uuid
    }

    /// The workout Pulse already wrote for the run `sessionID`, found by its external identifier; `nil` if the read
    /// fails (locked iPhone) or finds nothing.
    private func savedWorkout(for sessionID: UUID) async -> UUID? {
        let ownWorkout = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [sessionID.uuidString]),
            HKQuery.predicateForObjects(from: HKSource.default())
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(ownWorkout)], sortDescriptors: [], limit: 1)
        do {
            return try await descriptor.result(for: store).first?.uuid
        } catch {
            logger.failure("Reading the run already written failed", error)
            return nil
        }
    }

    /// Deletes the workout written by Pulse, its distance, its energy and its route.
    public func deleteWorkout(id: UUID) async throws {
        guard store.authorizationStatus(for: HKWorkoutType.workoutType()) == .sharingAuthorized else { return }
        let ownWorkout = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObject(with: id), HKQuery.predicateForObjects(from: HKSource.default())
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(ownWorkout)], sortDescriptors: [])
        let writer = HealthKitWorkoutWriter(store: store)
        let associated: [HKSampleType] = [HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning),
                                          HKQuantityType(.activeEnergyBurned)]
        for workout in try await descriptor.result(for: store) {
            let fromPulse = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForObjects(from: workout), HKQuery.predicateForObjects(from: HKSource.default())
            ])
            // Without write access to a type, Pulse could not have written anything to it.
            for type in associated where store.authorizationStatus(for: type) == .sharingAuthorized {
                try await writer.deleteObjects(of: type, matching: fromPulse)
            }
            try await store.delete(workout)
        }
    }

    /// The workout written by HealthKit on unlock, with no identifier known to Pulse, found by the run's identifier.
    public func deleteWorkout(forRun sessionID: UUID) async throws {
        guard let id = await savedWorkout(for: sessionID) else { return }
        try await deleteWorkout(id: id)
    }

    /// A recovery in progress is awaited first: the session it attaches is ended with the rest.
    public func discard() async {
        if let pending = lock.withLock({ recovery }) { _ = await pending.value }
        let (session, builder) = lock.withLock {
            let taken = (self.session, self.builder)
            self.session = nil
            self.builder = nil
            heartRates?.finish()
            heartRates = nil
            return taken
        }
        session?.end()
        builder?.discardWorkout()
    }

    // MARK: - Recovery after a crash

    /// Attaches the session HealthKit still keeps after a crash: the builder is restored by the system, but the data
    /// source has to be recreated. The heart rate is no longer delivered: its stream is lost with the process. Simultaneous calls
    /// (relaunch by the system from `AppDelegate`, recovery offer) share the same recovery.
    public func recoverActiveSession() async -> Bool {
        let task = lock.withLock {
            if let recovery { return recovery }
            let task = Task { await self.performRecovery() }
            recovery = task
            return task
        }
        let isRecording = await task.value
        lock.withLock { if recovery == task { recovery = nil } }
        return isRecording
    }

    private func performRecovery() async -> Bool {
        if let live = lock.withLock({ session }) { return Self.isAlive(live) }
        let recovered: HKWorkoutSession?
        do {
            recovered = try await store.recoverActiveWorkoutSession()
        } catch {
            logger.failure("Cannot resume the run session", error)
            return false
        }
        // A session of another kind (a run while this recorder is the mixed day, or the reverse) is not ours to attach.
        guard let recovered, Self.isAlive(recovered),
              recovered.workoutConfiguration.activityType == kind.activityType else { return false }
        let builder = recovered.associatedWorkoutBuilder()
        attach(recovered, builder: builder)
        let isAttached = lock.withLock {
            // A run started during the wait keeps its own session.
            guard session == nil else { return false }
            session = recovered
            self.builder = builder
            return true
        }
        // The session returned with no run to drive it is ended: it never runs alone.
        if !isAttached { recovered.end() }
        return isAttached
    }

    // MARK: - Internal

    private func attach(_ session: HKWorkoutSession, builder: HKLiveWorkoutBuilder) {
        let source = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        source.disableCollection(for: HKQuantityType(.distanceWalkingRunning))
        builder.dataSource = source
        session.delegate = self
        builder.delegate = self
    }

    private func takeLiveSession() -> (HKWorkoutSession, HKLiveWorkoutBuilder)? {
        lock.withLock {
            guard let session, let builder else { return nil }
            self.session = nil
            self.builder = nil
            heartRates?.finish()
            heartRates = nil
            return (session, builder)
        }
    }

    private static func isAlive(_ session: HKWorkoutSession) -> Bool {
        session.state == .running || session.state == .paused
    }

    /// A single sample from start to end: the filtered GPS distance, and only that. Without write access to distance,
    /// the workout goes out without it rather than failing.
    private func distanceSample(_ entry: RunWorkoutEntry) -> HKQuantitySample? {
        guard store.authorizationStatus(for: HKQuantityType(.distanceWalkingRunning)) == .sharingAuthorized,
              let meters = entry.distanceMeters, meters > 0, entry.end > entry.start else { return nil }
        return HKQuantitySample(type: HKQuantityType(.distanceWalkingRunning),
                                quantity: HKQuantity(unit: .meter(), doubleValue: meters), start: entry.start, end: entry.end)
    }

    /// A pause and its resume; a pause still open at the end has no resume.
    static func pauseEvents(_ entry: RunWorkoutEntry) -> [HKWorkoutEvent] {
        entry.pauses.flatMap { pause -> [HKWorkoutEvent] in
            guard pause.start >= entry.start, pause.start < entry.end else { return [] }
            var events = [HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: pause.start, duration: 0), metadata: nil)]
            if let end = pause.end, end < entry.end {
                events.append(HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: end, duration: 0), metadata: nil))
            }
            return events
        }
    }

    /// The route is a bonus: a failure leaves the workout without it, without reporting anything.
    private func saveRoute(_ points: [RunTrackPoint], for workout: HKWorkout) async {
        guard !points.isEmpty, store.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized else { return }
        let routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: .local())
        do {
            try await routeBuilder.insertRouteData(points.map(Self.location(from:)))
            _ = try await routeBuilder.finishRoute(with: workout, metadata: nil)
        } catch {
            routeBuilder.discard()
        }
    }

    static func location(from point: RunTrackPoint) -> CLLocation {
        CLLocation(coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude),
                   altitude: point.altitude ?? 0, horizontalAccuracy: point.horizontalAccuracy,
                   verticalAccuracy: point.altitude == nil ? -1 : point.verticalAccuracy ?? -1, timestamp: point.timestamp)
    }
}

// MARK: - Delegates

extension HealthKitRunRecorder: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    /// The run session ended outside Pulse (by the system): the heart rate stream ends. The end of the run then writes
    /// the workout without a live session if the session can no longer be ended.
    public func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                               from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        endHeartRates(of: workoutSession)
    }

    public func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        logger.failure("Run session failed", error)
        endHeartRates(of: workoutSession)
    }

    /// The heart rate stream of the current run, if `workoutSession` really is its session; a past session is ignored.
    private func endHeartRates(of workoutSession: HKWorkoutSession) {
        let continuation = lock.withLock { () -> AsyncStream<Double>.Continuation? in
            guard session === workoutSession else { return nil }
            let taken = heartRates
            heartRates = nil
            return taken
        }
        continuation?.finish()
    }

    /// The latest collected heart rate, delivered to the current run's stream; a builder from a past session is ignored.
    public func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let quantity = workoutBuilder.statistics(for: heartRate)?.mostRecentQuantity() else { return }
        let bpm = quantity.doubleValue(for: .count().unitDivided(by: .minute()))
        let continuation = lock.withLock { builder === workoutBuilder ? heartRates : nil }
        continuation?.yield(bpm)
    }

    public func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
#endif
