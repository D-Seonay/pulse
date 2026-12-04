import Foundation

/// L'envoi à la montre de la suppression d'un entraînement (spec V2c §12 a) : l'iPhone ne peut pas supprimer ce que l'app
/// montre a écrit. Implémenté par l'app au-dessus de WatchConnectivity, en livraison garantie ; sans montre, rien.
public protocol WatchWorkoutDeletionForwarding: Sendable {
    func forwardDeletion(workoutID: UUID) async
}

/// Doublure qui garde les entraînements envoyés, dans l'ordre.
public actor RecordingWatchWorkoutDeletionForwarder: WatchWorkoutDeletionForwarding {
    public private(set) var forwarded: [UUID] = []

    public init() {}

    public func forwardDeletion(workoutID: UUID) async {
        forwarded.append(workoutID)
    }
}
