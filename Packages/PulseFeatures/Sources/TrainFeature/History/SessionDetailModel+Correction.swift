import Foundation
import PulseServices

extension SessionDetailModel {
    /// La correction à ouvrir, depuis la séance telle qu'enregistrée.
    public func correction() -> SessionCorrection? {
        session.map(SessionCorrection.init(session:))
    }

    /// Les exercices de la séance et leurs séries corrigeables, dans l'ordre, pour la feuille de correction.
    public var correctableBlocks: [(name: String, setIDs: [UUID])] {
        blocks.compactMap { block in
            let ids = block.sets.filter { $0.type != .warmup }.map(\.id)
            return ids.isEmpty ? nil : (block.name, ids)
        }
    }
}
