import Foundation
import Synchronization

/// La version de l'app dont le recalcul complet des records a réussi.
public protocol RecordsRepairStore: Sendable {
    var repairedVersion: String? { get }
    func setRepairedVersion(_ version: String)
}

/// Version gardée dans `UserDefaults`. Seul le nom de la suite est retenu : `UserDefaults` n'est pas `Sendable`. Une
/// suppression totale vide la suite : le recalcul repart une fois, sur un historique vide.
public final class UserDefaultsRecordsRepairStore: RecordsRepairStore {
    static let repairedVersionKey = "pulse.records.repairedVersion"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var repairedVersion: String? { defaults.string(forKey: Self.repairedVersionKey) }

    public func setRepairedVersion(_ version: String) {
        defaults.set(version, forKey: Self.repairedVersionKey)
    }
}

/// Version en mémoire, pour les tests et les aperçus.
public final class InMemoryRecordsRepairStore: RecordsRepairStore {
    private let version: Mutex<String?>

    public init(_ version: String? = nil) {
        self.version = Mutex(version)
    }

    public var repairedVersion: String? { version.withLock { $0 } }

    public func setRepairedVersion(_ version: String) {
        self.version.withLock { $0 = version }
    }
}

/// Le recalcul complet des records qui répare ce que la fin de séance ne refait plus (#214) : elle ne recalcule que les
/// exercices de la séance, là où elle recalculait tout. Les records d'un exercice qu'on ne refait pas restaient donc tels
/// quels après une mise à jour qui change le calcul (charges au centième de kilo, #196), un recalcul raté ou un import iCloud
/// venu d'un autre appareil. Ce recalcul tourne une fois par version de l'app, et une fois après un changement venu de
/// l'extérieur, au premier plan et hors de l'écran ; la version n'est retenue que s'il réussit.
public actor RecordsRepair {
    private let store: any RecordsRepairStore
    private let appVersion: String
    private let recompute: @Sendable () async throws -> Void
    /// Un changement venu de l'extérieur attend son recalcul.
    private var hasExternalChange = false
    private var isRunning = false

    public init(store: any RecordsRepairStore, appVersion: String, recompute: @escaping @Sendable () async throws -> Void) {
        self.store = store
        self.appVersion = appVersion
        self.recompute = recompute
    }

    /// Un import iCloud a apporté des séances, des séries, des exercices perso ou des records : le prochain passage recalcule.
    /// La racine ne l'appelle pas pour un import qui n'y touche pas ni pour un changement de fuseau (#275) : chaque recalcul
    /// complet passe par la file de `RecordsService`, où la fin de séance attendrait derrière lui. Un recalcul fait sur un
    /// historique encore partiel réussit en laissant de côté les exercices qui l'attendent (`RecordsService`) : la demande
    /// n'est pas gardée, elle relirait tout l'historique à chaque retour dans l'app ; l'import qui apporte les séries manquantes
    /// en refait une.
    public func noteExternalChange() {
        hasExternalChange = true
    }

    /// Recalcule si cette version ne l'a pas encore fait ou si un changement extérieur l'attend. Rend vrai quand un recalcul
    /// a réussi. Un passage arrivé pendant un recalcul ne fait rien ; un échec laisse tout à refaire au passage suivant.
    @discardableResult
    public func runIfNeeded() async -> Bool {
        guard !isRunning, hasExternalChange || store.repairedVersion != appVersion else { return false }
        isRunning = true
        defer { isRunning = false }
        // Un changement arrivé pendant le recalcul demandera le sien.
        let hadExternalChange = hasExternalChange
        hasExternalChange = false
        do {
            try await recompute()
        } catch {
            hasExternalChange = hasExternalChange || hadExternalChange
            logger.failure("Recalcul complet des records non fait", error)
            return false
        }
        store.setRepairedVersion(appVersion)
        return true
    }
}
