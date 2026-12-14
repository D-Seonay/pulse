import Foundation
import PulseServices
#if os(iOS)
import UIKit
#endif

/// Ce que le minuteur de repos en plein écran (issue #184) demande au téléphone, et le réglage qui l'ouvre tout seul. Le modèle
/// passe par ce biais pour que les tests vérifient que la veille est rendue sur chaque chemin de fermeture.
public struct RestScreenControl: Sendable {
    /// `true` à l'apparition du plein écran : l'écran reste allumé et le paysage est permis ; `false` à sa disparition : la
    /// veille et le portrait reviennent. Appelé une fois à chaque apparition et à chaque disparition.
    var setPresented: @MainActor @Sendable (Bool) -> Void
    /// Le réglage « Repos en plein écran automatiquement ».
    var opensAutomatically: @MainActor @Sendable () -> Bool

    init(setPresented: @escaping @MainActor @Sendable (Bool) -> Void,
         opensAutomatically: @escaping @MainActor @Sendable () -> Bool) {
        self.setPresented = setPresented
        self.opensAutomatically = opensAutomatically
    }

    /// L'iPhone : la veille de l'écran (comme la feuille de mobilité), l'orientation, et le réglage lu dans `UserDefaults`.
    public static let system = RestScreenControl(setPresented: { presented in
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = presented
        LiveSessionOrientation.allowLandscape(presented)
        #endif
    }, opensAutomatically: {
        UserDefaults.standard.bool(forKey: LiveSessionPreferences.restFullScreenKey)
    })
}

#if os(iOS)
/// L'orientation de l'iPhone : l'app reste en portrait, sauf pendant le minuteur de repos en plein écran, qu'on lit téléphone
/// posé à l'horizontale. `AppDelegate` la donne à iOS (`application(_:supportedInterfaceOrientationsFor:)`).
@MainActor
public enum LiveSessionOrientation {
    public private(set) static var supported: UIInterfaceOrientationMask = .portrait

    /// Permet le paysage, ou revient au portrait en faisant pivoter l'écran s'il le faut.
    static func allowLandscape(_ allowed: Bool) {
        let mask: UIInterfaceOrientationMask = allowed ? .allButUpsideDown : .portrait
        guard mask != supported else { return }
        supported = mask
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                var controller = window.rootViewController
                while let current = controller {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = current.presentedViewController
                }
            }
            if !allowed { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) }
        }
    }
}
#endif
