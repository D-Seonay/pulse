import Foundation

/// Les entraînements qu'Apple Santé apporte à Pulse : les courses et les vélos enregistrés par la montre (spec M6 §3).
public enum WorkoutSignal: String, Sendable, CaseIterable {
    case run
    case ride

    public var kind: HealthSampleKind {
        switch self {
        case .run: .run
        case .ride: .ride
        }
    }

    public var sessionKind: SessionKind {
        switch self {
        case .run: .run
        case .ride: .ride
        }
    }
}

/// Lecture ancrée des entraînements d'Apple Santé. Implémenté par `PulseHealth` ; à part de `HealthSampleSource` pour que les
/// sources qui ne lisent que les nuits n'aient rien à fournir.
public protocol HealthWorkoutSource: Sendable {
    /// Ce qui a changé pour un type d'entraînement depuis `anchor`, en ne regardant que ceux commencés après `start`. Chaque
    /// entraînement ajouté porte son début, sa fin, sa durée, sa distance et sa fréquence cardiaque moyenne quand Apple Santé les a.
    func workoutChanges(of signal: WorkoutSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges

    /// Ce qui a changé depuis `anchor` pour les entraînements autres que course et vélo, commencés après `start`. Chaque
    /// entraînement ajouté est de type `.otherWorkout`, sa famille (`WorkoutFamily.rawValue`) dans `value`.
    func otherWorkoutChanges(since anchor: Data?, from start: Date) async throws -> HealthSampleChanges
}

/// Une source qui ne lit pas les autres entraînements.
public struct OtherWorkoutsUnsupported: Error, Equatable {
    public init() {}
}

extension HealthWorkoutSource {
    /// Par défaut, une source ne lit pas les autres entraînements : la lecture échoue et le cache reste tel quel.
    public func otherWorkoutChanges(since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        throw OtherWorkoutsUnsupported()
    }
}

/// Ce qu'Apple Santé sait du parcours d'une course : ses échantillons de distance et, quand il existe, son tracé
/// (`HKWorkoutRoute`). Lu le temps du calcul du meilleur segment, jamais gardé.
public struct HealthRunPath: Sendable, Equatable {
    public var distances: [RunDistanceSample]
    /// Vide si la course n'a pas de tracé, ou si ses échantillons de distance suffisent : il n'est alors pas lu.
    public var route: [RunTrackPoint]

    public init(distances: [RunDistanceSample] = [], route: [RunTrackPoint] = []) {
        self.distances = distances
        self.route = route
    }
}

/// Lecture du parcours d'une course d'Apple Santé, pour son meilleur segment sur 5 km, 10 km et semi. Implémenté par
/// `PulseHealth`.
public protocol HealthRunPathSource: Sendable {
    /// Le parcours de l'entraînement d'identifiant `healthKitUUID` ; `nil` s'il n'est plus dans Apple Santé.
    func runPath(healthKitUUID: String) async throws -> HealthRunPath?
}
