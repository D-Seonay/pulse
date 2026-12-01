import PulseDomain
import WidgetFeature
import WidgetKit

/// L'unité de poids de l'app : celle du profil, posée dans `PulseUnits` pour les écrans et partagée avec l'extension des widgets
/// et des Live Activities par le groupe d'apps.
enum SharedWeightUnit {
    /// Au lancement, avant la lecture du profil : la dernière unité partagée, pour que les premiers textes (raccourcis Siri,
    /// notifications, premier écran) soient déjà dans la bonne unité.
    static func restore(store: WidgetUnitsStore = .appGroup()) {
        store.apply()
    }

    /// Le profil chargé ou réenregistré : son unité devient celle de l'app et des widgets, qui se rechargent si elle a changé.
    static func apply(_ unit: WeightUnit, store: WidgetUnitsStore = .appGroup()) {
        PulseUnits.setWeightUnit(unit)
        if store.write(unit) { WidgetCenter.shared.reloadAllTimelines() }
    }
}
