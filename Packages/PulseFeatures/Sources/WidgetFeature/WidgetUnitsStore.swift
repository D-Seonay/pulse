import Foundation
import PulseDomain

/// L'unité de poids choisie dans Réglages (kilos ou livres), dans les préférences du groupe d'apps que l'app et l'extension
/// partagent : l'app l'écrit à chaque chargement ou changement du profil, les widgets et les Live Activities la relisent avant
/// d'écrire un poids. La distance n'y est pas : elle suit la région, que l'extension lit elle-même. Des kilos tant que rien n'est
/// écrit.
public struct WidgetUnitsStore: Sendable {
    public static let key = "widget.weightUnit"

    private let suiteName: String

    /// `suiteName` : le groupe d'apps de Pulse, ou une suite à part dans les tests.
    public init(suiteName: String = WidgetSnapshotFile.appGroupIdentifier) {
        self.suiteName = suiteName
    }

    /// Les préférences du groupe d'apps.
    public static func appGroup() -> WidgetUnitsStore {
        WidgetUnitsStore()
    }

    /// L'unité partagée ; des kilos sans valeur écrite ou pour une valeur inconnue.
    public func read() -> WeightUnit {
        defaults?.string(forKey: Self.key).flatMap(WeightUnit.init(rawValue:)) ?? .kg
    }

    /// Pose l'unité partagée comme unité de poids du processus (`PulseUnits.current`).
    public func apply() {
        PulseUnits.setWeightUnit(read())
    }

    /// Rend `false` sans rien écrire quand l'unité partagée est déjà celle-ci : les widgets n'ont pas à se recharger.
    @discardableResult
    public func write(_ unit: WeightUnit) -> Bool {
        guard let defaults, defaults.string(forKey: Self.key) != unit.rawValue else { return false }
        defaults.set(unit.rawValue, forKey: Self.key)
        return true
    }

    /// Revient aux kilos (suppression totale des données).
    public func clear() {
        defaults?.removeObject(forKey: Self.key)
    }

    private var defaults: UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }
}
