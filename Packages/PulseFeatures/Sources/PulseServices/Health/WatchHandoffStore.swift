import Foundation
import Synchronization

/// Une séance enregistrée dont la montre doit écrire l'entraînement Santé (spec V2c §5.6) : son identifiant et son heure de fin.
/// Après un compte rendu « écrit » qui n'a pas pu aller au bout, elle garde aussi ce qu'il reste à faire, rejoué par le
/// rattrapage jusqu'à ce que la séance ait un seul entraînement relié.
public struct WatchHandoff: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var endedAt: Date
    /// L'entraînement de la montre, connu par son compte rendu, encore à relier. Les deux entraînements portent la séance en
    /// métadonnée : une recherche par séance ne les distinguerait pas.
    public var watchWorkoutID: UUID?
    /// L'entraînement de l'iPhone, remplacé par celui de la montre, encore à supprimer.
    public var replacedWorkoutID: UUID?

    public init(sessionID: UUID, endedAt: Date, watchWorkoutID: UUID? = nil, replacedWorkoutID: UUID? = nil) {
        self.sessionID = sessionID
        self.endedAt = endedAt
        self.watchWorkoutID = watchWorkoutID
        self.replacedWorkoutID = replacedWorkoutID
    }

    /// Vrai quand un compte rendu « écrit » attend la fin de son traitement : rejoué sans attendre l'heure du rattrapage.
    var hasPendingWork: Bool {
        watchWorkoutID != nil || replacedWorkoutID != nil
    }
}

/// Les passations en attente, propres à l'appareil (spec V2c §6) : jamais synchronisées, elles évitent une version de schéma.
/// Une seule par séance : ajouter celle d'une séance déjà notée la remplace.
public protocol WatchHandoffStore: Sendable {
    func all() -> [WatchHandoff]
    func add(_ handoff: WatchHandoff)
    func remove(_ sessionID: UUID)
}

/// Les passations dans les préférences locales de l'iPhone, en un tableau JSON. Un verrou tient chaque lecture-écriture d'un
/// bloc : deux ajouts simultanés ne s'effacent pas l'un l'autre. Une valeur illisible compte pour aucune passation.
public final class UserDefaultsWatchHandoffStore: WatchHandoffStore {
    public static let key = "pulse.watch.handoffs"

    private let suiteName: String?
    private let lock = Mutex(())

    /// `nil` : les préférences standard de l'app.
    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    public func all() -> [WatchHandoff] {
        lock.withLock { _ in read() }
    }

    public func add(_ handoff: WatchHandoff) {
        lock.withLock { _ in write(read().filter { $0.sessionID != handoff.sessionID } + [handoff]) }
    }

    public func remove(_ sessionID: UUID) {
        lock.withLock { _ in
            let handoffs = read()
            guard handoffs.contains(where: { $0.sessionID == sessionID }) else { return }
            write(handoffs.filter { $0.sessionID != sessionID })
        }
    }

    /// Relue à chaque appel, comme les autres magasins de préférences : `UserDefaults` n'est pas `Sendable`.
    private var defaults: UserDefaults? {
        suiteName.map { UserDefaults(suiteName: $0) } ?? .standard
    }

    private func read() -> [WatchHandoff] {
        guard let data = defaults?.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([WatchHandoff].self, from: data)) ?? []
    }

    private func write(_ handoffs: [WatchHandoff]) {
        guard let data = try? JSONEncoder().encode(handoffs) else { return }
        defaults?.set(data, forKey: Self.key)
    }
}

/// Doublure en mémoire.
public final class InMemoryWatchHandoffStore: WatchHandoffStore {
    private let handoffs = Mutex<[WatchHandoff]>([])

    public init() {}

    public func all() -> [WatchHandoff] {
        handoffs.withLock { $0 }
    }

    public func add(_ handoff: WatchHandoff) {
        handoffs.withLock { $0 = $0.filter { $0.sessionID != handoff.sessionID } + [handoff] }
    }

    public func remove(_ sessionID: UUID) {
        handoffs.withLock { $0.removeAll { $0.sessionID == sessionID } }
    }
}
