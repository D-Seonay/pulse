import Foundation
import Synchronization

/// Depuis quand chaque série dont un record dépend est vue manquante (#275) : le recalcul des records ne l'attend que
/// `RecordsService.missingSetGrace`. Le compte part de l'appareil, pas de la date du record : sur un nouvel iPhone, un record
/// vieux de deux ans est attendu autant qu'un autre.
public protocol MissingSetLog: Sendable {
    func firstSeen() -> [UUID: Date]
    func setFirstSeen(_ dates: [UUID: Date])
}

/// Dates gardées dans `UserDefaults`, dans la suite que la suppression totale vide. Seul le nom de la suite est retenu :
/// `UserDefaults` n'est pas `Sendable`.
public final class UserDefaultsMissingSetLog: MissingSetLog {
    static let key = "pulse.records.missingSetsFirstSeen"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func firstSeen() -> [UUID: Date] {
        let stored = defaults.dictionary(forKey: Self.key) as? [String: Date] ?? [:]
        return Dictionary(stored.compactMap { key, date in UUID(uuidString: key).map { ($0, date) } }) { first, _ in first }
    }

    public func setFirstSeen(_ dates: [UUID: Date]) {
        defaults.set(Dictionary(uniqueKeysWithValues: dates.map { ($0.key.uuidString, $0.value) }), forKey: Self.key)
    }
}

/// Dates en mémoire, pour les tests et les aperçus.
public final class InMemoryMissingSetLog: MissingSetLog {
    private let dates = Mutex<[UUID: Date]>([:])

    public init() {}

    public func firstSeen() -> [UUID: Date] { dates.withLock { $0 } }

    public func setFirstSeen(_ dates: [UUID: Date]) { self.dates.withLock { $0 = dates } }
}
