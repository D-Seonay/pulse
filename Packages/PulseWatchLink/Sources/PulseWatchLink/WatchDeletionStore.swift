import Foundation
import Synchronization

/// Les entraînements que l'iPhone a demandé à la montre de supprimer (spec V2c §12 a), gardés jusqu'à ce que HealthKit l'ait
/// fait : une montre verrouillée refuse la suppression, et l'app peut être suspendue avant la fin. Chaque identifiant n'y est
/// qu'une fois, dans l'ordre des demandes.
public protocol WatchDeletionStore: Sendable {
    func all() -> [UUID]
    func add(_ workoutID: UUID)
    func remove(_ workoutID: UUID)
}

/// Les suppressions en attente dans les préférences de l'app montre (`UserDefaults`, raison CA92.1 du manifeste) : de simples
/// identifiants d'entraînements, aucune donnée de santé.
public final class UserDefaultsWatchDeletionStore: WatchDeletionStore {
    public static let key = "pulse.watch.pendingWorkoutDeletions"

    private let suiteName: String?
    private let lock = Mutex(())

    /// `nil` : les préférences standard de l'app.
    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    public func all() -> [UUID] {
        lock.withLock { _ in read() }
    }

    public func add(_ workoutID: UUID) {
        lock.withLock { _ in
            let pending = read()
            guard !pending.contains(workoutID) else { return }
            write(pending + [workoutID])
        }
    }

    public func remove(_ workoutID: UUID) {
        lock.withLock { _ in
            let pending = read()
            guard pending.contains(workoutID) else { return }
            write(pending.filter { $0 != workoutID })
        }
    }

    /// Relue à chaque appel : `UserDefaults` n'est pas `Sendable`.
    private var defaults: UserDefaults? {
        suiteName.map { UserDefaults(suiteName: $0) } ?? .standard
    }

    private func read() -> [UUID] {
        (defaults?.stringArray(forKey: Self.key) ?? []).compactMap(UUID.init(uuidString:))
    }

    private func write(_ pending: [UUID]) {
        defaults?.set(pending.map(\.uuidString), forKey: Self.key)
    }
}

/// Doublure en mémoire, pour les tests et les aperçus.
public final class InMemoryWatchDeletionStore: WatchDeletionStore {
    private let pending = Mutex<[UUID]>([])

    public init() {}

    public func all() -> [UUID] {
        pending.withLock { $0 }
    }

    public func add(_ workoutID: UUID) {
        pending.withLock { if !$0.contains(workoutID) { $0.append(workoutID) } }
    }

    public func remove(_ workoutID: UUID) {
        pending.withLock { $0.removeAll { $0 == workoutID } }
    }
}
