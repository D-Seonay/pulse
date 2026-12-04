import Foundation
import Synchronization

/// Le réglage « Ouvrir Pulse sur la montre au début d'une séance » (spec V2c §4.1, Q4), gardé par appareil, dans la suite de
/// préférences que la suppression totale vide.
protocol WatchPreferencesStore: Sendable {
    /// Vrai par défaut, tant que l'utilisateur ne l'a pas coupé.
    var opensWatchAppOnStart: Bool { get }
    func setOpensWatchAppOnStart(_ on: Bool)
}

/// Réglage gardé dans `UserDefaults`. Seul le nom de la suite est retenu : `UserDefaults` n'est pas `Sendable`.
final class UserDefaultsWatchPreferencesStore: WatchPreferencesStore {
    static let opensOnStartKey = "pulse.watch.opensOnStart"

    private let suiteName: String?

    /// `nil` : les préférences standard de l'app.
    init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    var opensWatchAppOnStart: Bool {
        defaults.object(forKey: Self.opensOnStartKey) as? Bool ?? true
    }

    func setOpensWatchAppOnStart(_ on: Bool) {
        defaults.set(on, forKey: Self.opensOnStartKey)
    }
}

/// Réglage en mémoire, pour les tests.
final class InMemoryWatchPreferencesStore: WatchPreferencesStore {
    private let opens: Mutex<Bool>

    init(opensWatchAppOnStart: Bool = true) {
        opens = Mutex(opensWatchAppOnStart)
    }

    var opensWatchAppOnStart: Bool {
        opens.withLock { $0 }
    }

    func setOpensWatchAppOnStart(_ on: Bool) {
        opens.withLock { $0 = on }
    }
}
