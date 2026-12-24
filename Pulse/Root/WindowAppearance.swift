import PulseDesignSystem
import PulseDomain
import SwiftUI
import UIKit

extension View {
    /// Imposes the profile appearance on the window: light, dark, or the system one. `preferredColorScheme` gives it to
    /// SwiftUI; the window gets the same value, so that going back to « Système » after Clair or Sombre applies without
    /// relaunching the app (`preferredColorScheme(nil)` alone may leave the previous appearance in place). Screens that
    /// impose their own (live session, recap) keep it: their presentation comes before the window.
    func windowAppearance(_ appearance: Appearance) -> some View {
        preferredColorScheme(appearance.colorScheme)
            .background(WindowAppearanceSetter(style: appearance.interfaceStyle).allowsHitTesting(false))
    }
}

extension Appearance {
    /// The UIKit interface style of the appearance: `.unspecified` follows the system.
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// An empty view that sets `overrideUserInterfaceStyle` of its window, as soon as it enters it and on each change.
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
