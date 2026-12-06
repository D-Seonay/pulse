import PulseDomain
import PulsePersistence
import WidgetFeature

extension AppDependencies {
    /// L'apparence retenue au dernier lancement, à montrer avant que le profil ne soit lu : celle que le passage du jour et les
    /// réglages écrivent dans les préférences du groupe d'apps pour les widgets (`WidgetThemeStore`). Sans elle, un profil en
    /// sombre s'ouvrait sur un éclair clair (#208). Clair sur un magasin en mémoire et dans le mode disque des tests d'interface,
    /// qui n'écrivent jamais dans le groupe d'apps ; Clair aussi tant que rien n'y est écrit et après une suppression totale.
    var launchAppearance: Appearance {
        guard storeMode != .inMemory, !launch.storeOnDisk else { return .light }
        return WidgetThemeStore.appGroup().readAppearance()
    }
}
