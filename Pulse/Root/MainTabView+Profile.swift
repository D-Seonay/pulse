import LiveSessionFeature
import PlanningFeature
import ProfileFeature
import PulseDesignSystem
import StatsFeature
import SupplementsFeature
import SwiftUI
import TipKit

/// Les écrans de la cible app que l'onglet Profil pousse, rangés à part pour garder `MainTabView` sous la longueur permise.
extension MainTabView {
    /// Les écrans de la cible app que l'onglet Profil pousse : le diagnostic Apple Santé (Paramètres), la confirmation de
    /// suppression et, en Debug seulement, l'écran « Données » (Mes données).
    var profileScreens: ProfileAppScreens {
        let dependencies = dependencies
        return ProfileAppScreens(
            healthDiagnostics: { AnyView(Self.healthDiagnosticsScreen(dependencies: dependencies)) },
            dataDebug: dataDebugScreen,
            eraseConfirmation: { onErased in AnyView(EraseSheet(dependencies: dependencies, onErased: onErased)) },
            reviewTips: { await PulseTips.review(Self.allTips) })
    }

    /// Le diagnostic Apple Santé, lu à l'ouverture : poussé depuis les Paramètres, ou en feuille depuis l'accueil.
    static func healthDiagnosticsScreen(dependencies: AppDependencies) -> HealthDiagnosticsView {
        HealthDiagnosticsView(model: HealthDiagnosticsModel(dependencies: dependencies, today: dependencies.now()))
    }

    /// « Vérifier l'accès » du check-in de l'accueil (« Pas de données de nuit ») : le même diagnostic que les Paramètres, en
    /// feuille ; la croix la referme.
    var healthDiagnosticsSheet: some View {
        NavigationStack {
            Self.healthDiagnosticsScreen(dependencies: dependencies)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { router.showsHealthDiagnostics = false }
                    }
                }
        }
    }

    /// Les astuces des gestes cachés de toutes les features, que « Revoir les astuces » remet en jeu (issue #100).
    static var allTips: [any Tip] {
        LiveSessionTips.all + SupplementsTips.all + PlanningTips.all + StatsTips.all
    }

    /// L'écran de debug « Données » (données d'exemple, inspection des tables) n'existe pas en Release (spec M7 §16).
    var dataDebugScreen: (() -> AnyView)? {
        #if DEBUG
        let dependencies = dependencies
        let onErased = onErased
        return { AnyView(DataDebugView(model: DataDebugModel(dependencies: dependencies), onErased: onErased)) }
        #else
        return nil
        #endif
    }
}
