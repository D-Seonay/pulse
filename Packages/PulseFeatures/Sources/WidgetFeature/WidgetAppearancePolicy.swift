import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Ce que devient un widget selon ce que le système en fait : écran d'accueil en couleur pleine, teinté ou transparent
/// (`widgetRenderingMode` accentué), écran verrouillé et StandBy la nuit (vibrant), StandBy le jour (couleur pleine, mais sans
/// le fond du conteneur).
public enum WidgetAppearancePolicy {
    /// L'apparence à imposer au widget : celle choisie dans l'app (issue #185), sur l'écran d'accueil en couleur pleine, posé sur
    /// son fond. Sinon `nil`, et le système garde la sienne : sans fond (StandBy), l'encre claire imposée tomberait sur le noir de
    /// la veille ; teinté ou vibrant, le système recolore tout d'après l'opacité ou la luminance.
    public static func colorScheme(
        for appearance: Appearance,
        isHomeScreen: Bool,
        isFullColor: Bool,
        showsBackground: Bool
    ) -> ColorScheme? {
        guard isHomeScreen, isFullColor, showsBackground else { return nil }
        return appearance.colorScheme
    }

    /// Vrai quand le widget doit s'écrire en monochrome (`pulseMonochrome`) : tout mode de rendu autre que la couleur pleine.
    public static func isMonochrome(isFullColor: Bool) -> Bool {
        !isFullColor
    }

    /// Vrai quand un widget posé sur un fond de couleur (le dégradé de Série) peut garder l'encre de ce fond : en couleur pleine,
    /// fond affiché. Sans fond ou teinté, cette encre (noire en sombre) tomberait sur le noir : le premier plan du système la
    /// remplace.
    public static func keepsBackgroundInk(isFullColor: Bool, showsBackground: Bool) -> Bool {
        isFullColor && showsBackground
    }
}
