import Foundation

/// Effacement de ce que Pulse a écrit dans Apple Santé. Implémenté par `PulseHealth` en M4 ; stub d'ici là.
public protocol HealthErasing: Sendable {
    func deleteAllSamplesWrittenByPulse() async throws
}

/// Ce que l'app montre a écrit dans Apple Santé : l'iPhone ne peut pas le supprimer (spec V2c §12 a). Il en envoie la demande
/// à la montre, en file (`transferUserInfo`) : elle la reçoit même hors de portée, si l'app montre est installée, et la fait
/// tant qu'elle a l'accès en écriture à Santé.
public protocol WatchWorkoutErasing: Sendable {
    func forwardDeletion(workoutID: UUID) async
}

/// Doublure qui compte les appels et lance `error` si fourni.
public final class StubHealthEraser: HealthErasing, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private let error: (any Error)?

    public init(error: (any Error)? = nil) {
        self.error = error
    }

    public var callCount: Int {
        lock.withLock { count }
    }

    public func deleteAllSamplesWrittenByPulse() async throws {
        lock.withLock { count += 1 }
        if let error { throw error }
    }
}
