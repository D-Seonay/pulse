import Foundation
import PulseDomain

/// The weight unit chosen in Settings (kilograms or pounds), in the preferences of the app group that the app and the
/// extension share: the app writes it at every load or change of the profile, the widgets and the Live Activities read it
/// again before writing a weight. Distance is not in it: it follows the region, which the extension reads itself.
/// Kilograms as long as nothing is written.
public struct WidgetUnitsStore: Sendable {
    public static let key = "widget.weightUnit"

    private let suiteName: String

    /// `suiteName`: Pulse's app group, or a separate suite in tests.
    public init(suiteName: String = WidgetSnapshotFile.appGroupIdentifier) {
        self.suiteName = suiteName
    }

    /// The app group preferences.
    public static func appGroup() -> WidgetUnitsStore {
        WidgetUnitsStore()
    }

    /// The shared unit; kilograms with no written value or for an unknown value.
    public func read() -> WeightUnit {
        defaults?.string(forKey: Self.key).flatMap(WeightUnit.init(rawValue:)) ?? .kg
    }

    /// Sets the shared unit as the process's weight unit (`PulseUnits.current`).
    public func apply() {
        PulseUnits.setWeightUnit(read())
    }

    /// Returns `false` without writing anything when the shared unit is already this one: the widgets do not need to reload.
    @discardableResult
    public func write(_ unit: WeightUnit) -> Bool {
        guard let defaults, defaults.string(forKey: Self.key) != unit.rawValue else { return false }
        defaults.set(unit.rawValue, forKey: Self.key)
        return true
    }

    /// Goes back to kilograms (full data deletion).
    public func clear() {
        defaults?.removeObject(forKey: Self.key)
    }

    private var defaults: UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }
}
