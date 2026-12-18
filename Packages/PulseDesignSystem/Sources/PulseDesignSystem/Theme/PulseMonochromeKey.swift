import SwiftUI

public extension EnvironmentValues {
    /// Vrai quand le système aplatit les couleurs : widget teinté ou transparent, écran verrouillé, StandBy la nuit. Les composants
    /// dessinent alors à l'encre du premier plan, et seules la forme et l'opacité distinguent ce que la couleur distinguait.
    /// L'extension des widgets le pose d'après `widgetRenderingMode` ; faux partout ailleurs.
    @Entry var pulseMonochrome: Bool = false
}
