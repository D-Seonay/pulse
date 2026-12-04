import Foundation
import PulseDomain

/// L'ambiance (Ivoire ou Acier) et l'apparence (Clair, Sombre ou Système) choisies dans les réglages, dans les préférences du
/// groupe d'apps que l'app et l'extension partagent : l'app les écrit, les widgets les lisent à chaque chronologie. À part de
/// l'instantané du jour, elles valent même avant le premier score. Ivoire et Clair tant que rien n'est écrit, comme l'app sans
/// profil.
public struct WidgetThemeStore: Sendable {
    public static let key = "widget.theme"
    public static let appearanceKey = "widget.appearance"

    private let suiteName: String

    /// `suiteName` : le groupe d'apps de Pulse, ou une suite à part dans les tests.
    public init(suiteName: String = WidgetSnapshotFile.appGroupIdentifier) {
        self.suiteName = suiteName
    }

    /// Les préférences du groupe d'apps.
    public static func appGroup() -> WidgetThemeStore {
        WidgetThemeStore()
    }

    /// L'ambiance partagée ; Ivoire sans valeur écrite ou pour une valeur inconnue.
    public func read() -> Theme {
        defaults?.string(forKey: Self.key).flatMap(Theme.init(rawValue:)) ?? .amber
    }

    /// Rend `false` sans rien écrire quand l'ambiance partagée est déjà celle-ci : les widgets n'ont pas à se recharger.
    @discardableResult
    public func write(_ theme: Theme) -> Bool {
        guard let defaults, defaults.string(forKey: Self.key) != theme.rawValue else { return false }
        defaults.set(theme.rawValue, forKey: Self.key)
        return true
    }

    /// L'apparence partagée ; Clair sans valeur écrite ou pour une valeur inconnue.
    public func readAppearance() -> Appearance {
        defaults?.string(forKey: Self.appearanceKey).flatMap(Appearance.init(rawValue:)) ?? .light
    }

    /// Rend `false` sans rien écrire quand l'apparence partagée est déjà celle-ci : les widgets n'ont pas à se recharger.
    @discardableResult
    public func write(_ appearance: Appearance) -> Bool {
        guard let defaults, defaults.string(forKey: Self.appearanceKey) != appearance.rawValue else { return false }
        defaults.set(appearance.rawValue, forKey: Self.appearanceKey)
        return true
    }

    /// Revient à Ivoire et Clair (suppression totale des données).
    public func clear() {
        defaults?.removeObject(forKey: Self.key)
        defaults?.removeObject(forKey: Self.appearanceKey)
    }

    private var defaults: UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }
}
