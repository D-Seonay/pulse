import Foundation
import PulseDomain

/// The theme (Ivory or Steel) and the appearance (Light, Dark or System) chosen in Settings, in the preferences of the app
/// group that the app and the extension share: the app writes them, the widgets read them at every timeline. Apart from
/// today's snapshot, they hold even before the first score. Ivory and Light as long as nothing is written, like the app
/// without a profile.
public struct WidgetThemeStore: Sendable {
    public static let key = "widget.theme"
    public static let appearanceKey = "widget.appearance"

    private let suiteName: String

    /// `suiteName`: Pulse's app group, or a separate suite in tests.
    public init(suiteName: String = WidgetSnapshotFile.appGroupIdentifier) {
        self.suiteName = suiteName
    }

    /// The app group preferences.
    public static func appGroup() -> WidgetThemeStore {
        WidgetThemeStore()
    }

    /// The shared theme; Ivory with no written value or for an unknown value.
    public func read() -> Theme {
        defaults?.string(forKey: Self.key).flatMap(Theme.init(rawValue:)) ?? .amber
    }

    /// Returns `false` without writing anything when the shared theme is already this one: the widgets do not need to reload.
    @discardableResult
    public func write(_ theme: Theme) -> Bool {
        guard let defaults, defaults.string(forKey: Self.key) != theme.rawValue else { return false }
        defaults.set(theme.rawValue, forKey: Self.key)
        return true
    }

    /// The shared appearance; Light with no written value or for an unknown value.
    public func readAppearance() -> Appearance {
        defaults?.string(forKey: Self.appearanceKey).flatMap(Appearance.init(rawValue:)) ?? .light
    }

    /// Returns `false` without writing when the shared appearance is already this one: the widgets do not need to reload.
    @discardableResult
    public func write(_ appearance: Appearance) -> Bool {
        guard let defaults, defaults.string(forKey: Self.appearanceKey) != appearance.rawValue else { return false }
        defaults.set(appearance.rawValue, forKey: Self.appearanceKey)
        return true
    }

    /// Goes back to Ivory and Light (full data deletion).
    public func clear() {
        defaults?.removeObject(forKey: Self.key)
        defaults?.removeObject(forKey: Self.appearanceKey)
    }

    private var defaults: UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }
}
