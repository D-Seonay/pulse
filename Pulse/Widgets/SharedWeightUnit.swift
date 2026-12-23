import PulseDomain
import WidgetFeature
import WidgetKit

/// The app's weight unit: the profile's, set in `PulseUnits` for the screens and shared with the widget and Live Activity
/// extension through the app group.
enum SharedWeightUnit {
    /// At launch, before the profile is read: the last shared unit, so the first texts (Siri shortcuts, notifications, first
    /// screen) are already in the right unit.
    static func restore(store: WidgetUnitsStore = .appGroup()) {
        store.apply()
    }

    /// The profile loaded or saved again: its unit becomes the app's and the widgets', which reload if it changed.
    static func apply(_ unit: WeightUnit, store: WidgetUnitsStore = .appGroup()) {
        PulseUnits.setWeightUnit(unit)
        if store.write(unit) { WidgetCenter.shared.reloadAllTimelines() }
    }
}
