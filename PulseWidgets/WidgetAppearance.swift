import PulseDesignSystem
import SwiftUI
import WidgetFeature
import WidgetKit

extension View {
    /// L'apparence et l'encre d'un widget, d'après ce que le système en fait (`WidgetAppearancePolicy`).
    ///
    /// Sur l'écran d'accueil en couleur pleine, posé sur son fond, un widget prend l'apparence choisie dans l'app (issue #185),
    /// partagée par le groupe d'apps : clair ou sombre imposé, ou celle du système pour « Système ». Clair tant que rien n'est
    /// partagé, comme l'app sans profil ; sans ça, l'apparence sombre du système passerait au noir un widget alors que l'app reste
    /// claire. Sans fond (StandBy), teinté, transparent ou sur l'écran verrouillé, le système garde son apparence : l'encre noire
    /// de l'apparence claire tomberait sur le noir de la veille (issue #329).
    ///
    /// Hors couleur pleine, `pulseMonochrome` passe les vues partagées et les composants à l'encre du premier plan.
    func pulseAppearance(for family: WidgetFamily) -> some View {
        modifier(PulseWidgetAppearance(family: family))
    }
}

private struct PulseWidgetAppearance: ViewModifier {
    let family: WidgetFamily

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    func body(content: Content) -> some View {
        let isFullColor = renderingMode == .fullColor
        let forced = WidgetAppearancePolicy.colorScheme(
            for: WidgetThemeStore.appGroup().readAppearance(),
            isHomeScreen: family.isHomeScreen,
            isFullColor: isFullColor,
            showsBackground: showsBackground
        )
        content
            .transformEnvironment(\.colorScheme) { scheme in
                if let forced {
                    scheme = forced
                }
            }
            .environment(\.pulseMonochrome, WidgetAppearancePolicy.isMonochrome(isFullColor: isFullColor))
    }
}

private extension WidgetFamily {
    /// Les tailles de l'écran d'accueil, en couleur pleine.
    var isHomeScreen: Bool {
        switch self {
        case .systemSmall, .systemMedium, .systemLarge: true
        default: false
        }
    }
}
