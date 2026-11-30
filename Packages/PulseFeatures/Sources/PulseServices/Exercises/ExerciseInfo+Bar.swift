import Foundation
import PulseDomain

extension ExerciseInfo {
    /// La barre de l'exercice s'il se charge en disques (barre, barre EZ, trap bar reconnue) : `chosen`, sinon celle que son
    /// matériel ou son nom laisse deviner, sinon l'olympique ; `nil` pour un exercice sans barre.
    public func barType(chosen: BarType?) -> BarType? {
        guard BarType.usesBar(equipment: equipment, name: barText) else { return nil }
        return BarType.resolved(chosen: chosen, equipment: equipment, name: barText)
    }

    /// La barre que l'exercice laisse deviner, sans choix retenu ; `nil` sans barre.
    public var guessedBarType: BarType? {
        barType(chosen: nil)
    }

    /// Le nom français, le nom anglais et l'identifiant du contenu : « Curl pupitre barre EZ », « EZ-Bar Preacher Curl ».
    private var barText: String {
        [name, englishName, reference.contentID].compactMap(\.self).joined(separator: " ")
    }
}
