import LiveSessionFeature
import PlanningFeature
import ProfileFeature
import PulseDesignSystem
import StatsFeature
import SupplementsFeature
import SwiftUI
import TipKit

/// The app target screens that the Profile tab pushes, kept apart to keep `MainTabView` under the allowed length.
extension MainTabView {
    /// The app target screens that the Profile tab pushes: the Apple Health diagnostics (Settings), the erase
    /// confirmation and, in Debug only, the « Données » screen (My Data).
    var profileScreens: ProfileAppScreens {
        let dependencies = dependencies
        return ProfileAppScreens(
            healthDiagnostics: { AnyView(Self.healthDiagnosticsScreen(dependencies: dependencies)) },
            dataDebug: dataDebugScreen,
            eraseConfirmation: { onErased in AnyView(EraseSheet(dependencies: dependencies, onErased: onErased)) },
            reviewTips: { await PulseTips.review(Self.allTips) })
    }

    /// The Apple Health diagnostics, read on opening: pushed from Settings, or as a sheet from Today.
    static func healthDiagnosticsScreen(dependencies: AppDependencies) -> HealthDiagnosticsView {
        HealthDiagnosticsView(model: HealthDiagnosticsModel(dependencies: dependencies, today: dependencies.now()))
    }

    /// « Vérifier l'accès » of the Today check-in (« Pas de données de nuit »): the same diagnostics as Settings, as a
    /// sheet; the cross closes it.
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

    /// The tips for the hidden gestures of all features, which « Revoir les astuces » puts back in play (issue #100).
    static var allTips: [any Tip] {
        LiveSessionTips.all + SupplementsTips.all + PlanningTips.all + StatsTips.all
    }

    /// The « Données » debug screen (sample data, table inspection) does not exist in Release (spec M7 §16).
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
