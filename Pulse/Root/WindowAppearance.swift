import PulseDesignSystem
import PulseDomain
import SwiftUI
import UIKit

extension View {
    /// Impose l'apparence du profil à la fenêtre : clair, sombre, ou celle du système. `preferredColorScheme` la donne à SwiftUI ;
    /// la fenêtre reçoit la même valeur, pour que le retour à « Système » après Clair ou Sombre s'applique sans relancer l'app
    /// (`preferredColorScheme(nil)` seul peut laisser l'apparence précédente en place). Les écrans qui imposent la leur (séance
    /// en direct, récap) la gardent : leur présentation passe avant la fenêtre.
    func windowAppearance(_ appearance: Appearance) -> some View {
        preferredColorScheme(appearance.colorScheme)
            .background(WindowAppearanceSetter(style: appearance.interfaceStyle).allowsHitTesting(false))
    }
}

extension Appearance {
    /// Le style d'interface UIKit de l'apparence : `.unspecified` suit le système.
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Une vue vide qui règle `overrideUserInterfaceStyle` de sa fenêtre, dès qu'elle y entre et à chaque changement.
private struct WindowAppearanceSetter: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> WindowAppearanceView {
        let view = WindowAppearanceView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: WindowAppearanceView, context: Context) {
        view.style = style
    }
}

private final class WindowAppearanceView: UIView {
    var style: UIUserInterfaceStyle = .light {
        didSet { apply() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    private func apply() {
        guard let window, window.overrideUserInterfaceStyle != style else { return }
        window.overrideUserInterfaceStyle = style
    }
}
