import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// What shows a superset in the card: the tight gap between its members, their joined corners, the stripe on the left edge
/// and the badge texts.
extension LiveExerciseCard {
    /// The gap between two cards of the same superset, and between two cards otherwise.
    nonisolated static let joinedSpacing: CGFloat = 4
    nonisolated static let cardSpacing: CGFloat = 12

    /// The gap below the card: tight when the next exercise is in the same superset.
    nonisolated static func spacingAfter(_ superset: SupersetPlace?) -> CGFloat {
        guard let superset, !superset.isLast else { return cardSpacing }
        return joinedSpacing
    }

    /// The background of a card row: rounded at the top on the first, at the bottom on the last. In a superset, a stripe
    /// runs along the left edge and the corners touching another member of the group are barely rounded: the cards read
    /// as one block.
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

    /// The width of a superset stripe.
    nonisolated static let stripeWidth: CGFloat = 4

    /// The corner of a card: fully rounded, or barely when it touches a card of the same superset.
    nonisolated static func cornerRadius(joined: Bool) -> CGFloat {
        joined ? 4 : PulseMetrics.radiusSmall
    }

    /// « avec Flexion des poignets »: the exercises chained in the same superset; `nil` with no other member.
    nonisolated static func supersetPartnersText(_ partners: [String]) -> String? {
        guard !partners.isEmpty else { return nil }
        let names = partners.formatted(.list(type: .and).locale(PulseLocale.current))
        return String(localized: "avec \(names)", bundle: .module)
    }

    /// « Super set A1, avec Flexion des poignets »: the badge and its neighbors, read in one go.
    nonisolated static func supersetSpokenText(_ superset: SupersetPlace) -> String {
        [supersetText(label: superset.label), supersetPartnersText(superset.partners)].compactMap { $0 }.joined(separator: ", ")
    }
}
