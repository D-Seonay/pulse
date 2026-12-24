import Foundation
import PulseServices
#if os(iOS)
import UIKit
#endif

/// What the full-screen rest timer (issue #184) asks of the phone, and the setting that opens it by itself. The model goes
/// through this so the tests check that the screen sleep is given back on every close path.
public struct RestScreenControl: Sendable {
    /// `true` when the full screen appears: the screen stays on and landscape is allowed; `false` when it disappears: the
    /// screen sleep and portrait come back. Called once at each appearance and each disappearance.
    var setPresented: @MainActor @Sendable (Bool) -> Void
    /// The « Repos en plein écran automatiquement » setting.
    var opensAutomatically: @MainActor @Sendable () -> Bool

    init(setPresented: @escaping @MainActor @Sendable (Bool) -> Void,
         opensAutomatically: @escaping @MainActor @Sendable () -> Bool) {
        self.setPresented = setPresented
        self.opensAutomatically = opensAutomatically
    }

    /// The iPhone: the screen sleep (like the mobility sheet), the orientation, and the setting read from `UserDefaults`.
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
/// The iPhone orientation: the app stays in portrait, except during the full-screen rest timer, which is read with the
/// phone lying flat. `AppDelegate` gives it to iOS (`application(_:supportedInterfaceOrientationsFor:)`).
@MainActor
public enum LiveSessionOrientation {
    public private(set) static var supported: UIInterfaceOrientationMask = .portrait

    /// Allows landscape, or goes back to portrait by rotating the screen if needed.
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
