import Foundation
import PulseDomain

extension ExerciseInfo {
    /// The exercise's bar if it is loaded with plates (barbell, EZ bar, recognized trap bar): `chosen`, otherwise the one its
    /// equipment or name suggests, otherwise the Olympic bar; `nil` for an exercise without a bar.
    public func barType(chosen: BarType?) -> BarType? {
        guard BarType.usesBar(equipment: equipment, name: barText) else { return nil }
        return BarType.resolved(chosen: chosen, equipment: equipment, name: barText)
    }

    /// The bar the exercise suggests, with no choice kept; `nil` without a bar.
    public var guessedBarType: BarType? {
        barType(chosen: nil)
    }

    /// The French name, the English name and the content identifier: « Curl pupitre barre EZ », « EZ-Bar Preacher Curl ».
    private var barText: String {
        [name, englishName, reference.contentID].compactMap(\.self).joined(separator: " ")
    }
}
