import CoreLocation
import Foundation
import HealthKit
import PulseDomain

/// The path of an Apple Health run, for its best segment: the distance samples tied to the workout, otherwise its route
/// (`HKWorkoutRoute`). Nothing is kept or logged: only the computed durations are stored by the caller.
extension HealthKitReader: HealthRunPathSource {
    /// Fewer samples than this do not draw a run: the route is read instead.
    static let minimumDistanceSamples = 2

    /// The types read for the path, added after the first access request on some installs. The route never goes without
    /// the workout it belongs to: without it, Apple Health raises an exception that crashes the app.
    static var runPathTypes: Set<HKObjectType> {
        [HKWorkoutType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKSeriesType.workoutRoute()]
    }

    /// As long as reading distance and route has never been requested, Apple Health would return an empty path: the read
    /// fails, and the run is read again on the next run rather than kept at its average pace.
    public func runPath(healthKitUUID: String) async throws -> HealthRunPath? {
        guard let uuid = UUID(uuidString: healthKitUUID) else { return nil }
        let status = try await store.statusForAuthorizationRequest(toShare: [], read: Self.runPathTypes)
        guard status == .unnecessary else { throw RunPathNotRequested() }
        let lookup = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForObject(with: uuid))], sortDescriptors: [], limit: 1)
        guard let workout = try await lookup.result(for: store).first else { return nil }
        let linked = HKQuery.predicateForObjects(from: workout)

        let distanceQuery = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.distanceWalkingRunning), predicate: linked)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let distances = try await distanceQuery.result(for: store).map {
            RunDistanceSample(start: $0.startDate, end: $0.endDate, meters: $0.quantity.doubleValue(for: .meter()))
        }
        if distances.count >= Self.minimumDistanceSamples { return HealthRunPath(distances: distances) }
        return HealthRunPath(distances: distances, route: try await routePoints(linked: linked))
    }

    /// The points of the workout's first route, in time order, without invalid locations; empty if it has none.
    private func routePoints(linked: NSPredicate) async throws -> [RunTrackPoint] {
        let routeQuery = HKSampleQueryDescriptor(
            predicates: [.workoutRoute(linked)], sortDescriptors: [SortDescriptor(\.startDate)], limit: 1)
        guard let route = try await routeQuery.result(for: store).first else { return [] }
        var points: [RunTrackPoint] = []
        for try await location in HKWorkoutRouteQueryDescriptor(route).results(for: store) where location.horizontalAccuracy >= 0 {
            points.append(RunTrackPoint(
                timestamp: location.timestamp, latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                altitude: location.verticalAccuracy >= 0 ? location.altitude : nil,
                horizontalAccuracy: location.horizontalAccuracy,
                verticalAccuracy: location.verticalAccuracy >= 0 ? location.verticalAccuracy : nil))
        }
        return points.sorted { $0.timestamp < $1.timestamp }
    }
}

/// Reading the run paths has not been requested yet on this device.
struct RunPathNotRequested: Error {}
