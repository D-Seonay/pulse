import PulseDomain
import PulsePersistence
import WidgetFeature

extension AppDependencies {
    /// The appearance kept at the last launch, to show before the profile is read: the one the day's pass and the
    /// settings write into the app group preferences for the widgets (`WidgetThemeStore`). Without it, a dark profile
    /// opened on a light flash (#208). Light on an in-memory store and in the UI tests' disk mode, which never write to
    /// the app group; Light also while nothing is written there and after a full deletion.
    var launchAppearance: Appearance {
        guard storeMode != .inMemory, !launch.storeOnDisk else { return .light }
        return WidgetThemeStore.appGroup().readAppearance()
    }
}
