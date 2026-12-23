import Foundation

/// The texts for removals in the Session tab (issue #330): a confirmation message says what disappears and that it cannot
/// be undone; the « Retirer » button of a corrected set is spoken with its number.
extension TrainText {
    /// « Le bloc « 6 semaines, dès le lundi 5 janvier » est retiré du programme… »; without a summary, « Le bloc est retiré… ».
    static func blockRemovalMessage(_ summary: String?) -> String {
        guard let summary else {
            return String(localized: "Le bloc est retiré du programme, avec ses semaines prévues. Ça ne se défait pas.",
                          bundle: .module)
        }
        return String(localized: "Le bloc « \(summary) » est retiré du programme, avec ses semaines prévues. Ça ne se défait pas.",
                      bundle: .module)
    }

    /// « L'objectif « 100 kg × 5 » est effacé de cet exercice. Ça ne se défait pas. »
    static func goalRemovalMessage(_ goal: String) -> String {
        String(localized: "L'objectif « \(goal) » est effacé de cet exercice. Ça ne se défait pas.", bundle: .module)
    }

    /// « Retirer la série 2 »: the spoken name of a set's « Retirer » button, in a session correction.
    static func removeSetLabel(_ number: Int) -> String {
        String(localized: "Retirer la série \(number)", bundle: .module)
    }
}
