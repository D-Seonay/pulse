import Foundation
import PulseDomain
import PulseServices

/// Ce qui se lit sur la ligne d'un complément en plus de sa dose : son conseil, dessous, et son stock bas.
extension SupplementsModel {
    /// Les conseils du jour rangés : chacun sous la ligne du complément qu'il concerne ; un conseil sans complément affiché
    /// garde sa carte.
    public var advicePlacement: AdvicePlacement {
        Self.placeAdvice(overview.advice, items: moments.flatMap(\.items))
    }

    /// Où se lit chaque conseil : `rows` sous la ligne d'un complément (par identifiant), `loose` dans une carte à part.
    public struct AdvicePlacement: Equatable, Sendable {
        public var rows: [UUID: SupplementAdvice] = [:]
        public var loose: [SupplementAdvice] = []
    }

    /// Chaque conseil va sous le premier complément affiché qui le porte (les règles de `SupplementCatalog` ne changent pas) ;
    /// sans complément affiché pour lui, il reste dans `loose`.
    static func placeAdvice(_ advice: [SupplementAdvice], items: [SupplementDueItem]) -> AdvicePlacement {
        var placement = AdvicePlacement()
        for entry in advice {
            if let item = items.first(where: { SupplementCatalog.advice(for: $0)?.kind == entry.kind }) {
                placement.rows[item.id] = entry
            } else {
                placement.loose.append(entry)
            }
        }
        return placement
    }

    /// « 4 doses restantes » sur la ligne d'un complément au stock bas ; `nil` sinon.
    static func lowStockText(_ supplement: Supplement) -> String? {
        guard supplement.isLowOnStock, let stock = supplement.stockDoses else { return nil }
        let value = SupplementText.number(max(0, stock))
        return stock == 1
            ? String(localized: "1 dose restante", bundle: .module)
            : String(localized: "\(value) doses restantes", bundle: .module)
    }
}
