import CoreLocation
import Foundation
import HealthKit
import PulseDomain

/// Le parcours d'une course d'Apple Santé, pour son meilleur segment : les échantillons de distance associés à l'entraînement,
/// sinon son tracé (`HKWorkoutRoute`). Rien n'est gardé ni journalisé : seules les durées calculées sont rangées par l'appelant.
extension HealthKitReader: HealthRunPathSource {
    /// Moins d'échantillons que cela ne dessine pas une course : le tracé est lu à la place.
    static let minimumDistanceSamples = 2

    /// Les types lus pour le parcours, ajoutés après la première demande d'accès de certaines installations. Le tracé ne va
    /// jamais sans l'entraînement auquel il se rattache : sans lui, Apple Santé lève une exception qui fait planter l'app.
    static var runPathTypes: Set<HKObjectType> {
        [HKWorkoutType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKSeriesType.workoutRoute()]
    }

    /// Tant que la lecture de la distance et du tracé n'a jamais été demandée, Apple Santé rendrait un parcours vide : la lecture
    /// échoue, et la course est relue au passage suivant plutôt que retenue à l'allure moyenne.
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

    /// Les points du premier tracé de l'entraînement, dans l'ordre du temps, sans les positions invalides ; vide s'il n'en a pas.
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

/// La lecture du parcours des courses n'a pas encore été demandée sur cet appareil.
struct RunPathNotRequested: Error {}
