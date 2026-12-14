import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Ce qui montre un super set dans la carte : l'écart serré entre ses membres, leurs coins soudés, la bande sur le bord gauche
/// et les textes de la pastille.
extension LiveExerciseCard {
    /// L'écart entre deux cartes d'un même super set, et entre deux cartes sinon.
    nonisolated static let joinedSpacing: CGFloat = 4
    nonisolated static let cardSpacing: CGFloat = 12

    /// L'écart sous la carte : serré quand l'exercice suivant est du même super set.
    nonisolated static func spacingAfter(_ superset: SupersetPlace?) -> CGFloat {
        guard let superset, !superset.isLast else { return cardSpacing }
        return joinedSpacing
    }

    /// Le fond d'une ligne de la carte : arrondi en haut sur la première, en bas sur la dernière. Dans un super set, une bande
    /// court sur le bord gauche et les coins qui touchent un autre membre du groupe s'arrondissent à peine : les cartes se
    /// lisent comme un bloc.
    static func background(top: Bool = false, bottom: Bool = false, superset: SupersetPlace?, stripe: Color?) -> some View {
        let topRadius = top ? cornerRadius(joined: superset.map { !$0.isFirst } ?? false) : 0
        let bottomRadius = bottom ? cornerRadius(joined: superset.map { !$0.isLast } ?? false) : 0
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius, bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius, topTrailingRadius: topRadius, style: .continuous)
        return shape
            .fill(PulsePalette.surface)
            .overlay(alignment: .leading) {
                if let stripe { stripe.frame(width: stripeWidth) }
            }
            .clipShape(shape)
    }

    /// La largeur de la bande d'un super set.
    nonisolated static let stripeWidth: CGFloat = 4

    /// Le coin d'une carte : arrondi plein, ou à peine quand il touche une carte du même super set.
    nonisolated static func cornerRadius(joined: Bool) -> CGFloat {
        joined ? 4 : PulseMetrics.radiusSmall
    }

    /// « avec Flexion des poignets » : les exercices enchaînés dans le même super set ; `nil` sans autre membre.
    nonisolated static func supersetPartnersText(_ partners: [String]) -> String? {
        guard !partners.isEmpty else { return nil }
        let names = partners.formatted(.list(type: .and).locale(PulseLocale.current))
        return String(localized: "avec \(names)", bundle: .module)
    }

    /// « Super set A1, avec Flexion des poignets » : la pastille et ses voisins, lus d'un trait.
    nonisolated static func supersetSpokenText(_ superset: SupersetPlace) -> String {
        [supersetText(label: superset.label), supersetPartnersText(superset.partners)].compactMap { $0 }.joined(separator: ", ")
    }
}
