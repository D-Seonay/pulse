import PulseDesignSystem
import SwiftUI
import WidgetFeature
import WidgetKit

extension View {
    /// Sur l'écran d'accueil, un widget prend l'apparence choisie dans l'app (issue #185), partagée par le groupe d'apps : clair ou
    /// sombre imposé, ou celle du système pour « Système ». Clair tant que rien n'est partagé, comme l'app sans profil ; sans ça,
    /// l'apparence sombre du système passerait au noir un widget alors que l'app reste claire. Les familles de l'écran verrouillé
    /// gardent l'apparence du système, qui les teinte.
    func pulseAppearance(for family: WidgetFamily) -> some View {
        let appearance = WidgetThemeStore.appGroup().readAppearance()
        return transformEnvironment(\.colorScheme) { scheme in
            guard family.isHomeScreen, let forced = appearance.colorScheme else { return }
            scheme = forced
        }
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
