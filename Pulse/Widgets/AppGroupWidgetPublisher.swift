import PulseDomain
import WidgetFeature
import WidgetKit

/// Writes today's snapshot, the chosen theme and appearance to the app group, and asks the widgets to reload when one of them
/// changed (the weight unit goes through `SharedWeightUnit`). The widget is a comfort: a write error or a missing app group
/// never reaches the app.
struct AppGroupWidgetPublisher: WidgetPublishing {
    private let file: WidgetSnapshotFile?
    private let theme: WidgetThemeStore

    /// `file` is `nil` without an app group (device not signed for it): no snapshot is published.
    init(file: WidgetSnapshotFile?, theme: WidgetThemeStore = .appGroup()) {
        self.file = file
        self.theme = theme
    }

    func publish(_ snapshot: WidgetSnapshot) async {
        let changed: Bool
        do {
            changed = try file?.write(snapshot) ?? false
        } catch {
            logger.failure("Instantané du widget non écrit", error)
            return
        }
        guard changed else { return }
        reloadTimelines()
    }

    func publishTheme(_ theme: Theme) async {
        guard self.theme.write(theme) else { return }
        reloadTimelines()
    }

    func publishAppearance(_ appearance: Appearance) async {
        guard theme.write(appearance) else { return }
        reloadTimelines()
    }

    func clear() async {
        theme.clear()
        // No profile: back to kilograms, for the app and for the widgets.
        WidgetUnitsStore.appGroup().clear()
        PulseUnits.setWeightUnit(.kg)
        do {
            try file?.delete()
        } catch {
            logger.failure("Instantané du widget non effacé", error)
        }
        reloadTimelines()
    }

    private func reloadTimelines() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
