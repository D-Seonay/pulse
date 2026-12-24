import Foundation
import PulseDomain
import PulseServices

/// What reads on a supplement's row besides its dose: its advice, below, and its low stock.
extension SupplementsModel {
    /// Today's advice sorted: each under the row of the supplement it concerns; advice with no displayed supplement keeps its
    /// card.
    public var advicePlacement: AdvicePlacement {
        Self.placeAdvice(overview.advice, items: moments.flatMap(\.items))
    }

    /// Where each piece of advice reads: `rows` under a supplement's row (by identifier), `loose` in a separate card.
    public struct AdvicePlacement: Equatable, Sendable {
        public var rows: [UUID: SupplementAdvice] = [:]
        public var loose: [SupplementAdvice] = []
    }

    /// Each piece of advice goes under the first displayed supplement that carries it (the `SupplementCatalog` rules do not
    /// change); with no displayed supplement for it, it stays in `loose`.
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

    /// « 4 doses restantes » on the row of a low-stock supplement; `nil` otherwise.
    static func lowStockText(_ supplement: Supplement) -> String? {
        guard supplement.isLowOnStock, let stock = supplement.stockDoses else { return nil }
        let value = SupplementText.number(max(0, stock))
        return stock == 1
            ? String(localized: "1 dose restante", bundle: .module)
            : String(localized: "\(value) doses restantes", bundle: .module)
    }
}
