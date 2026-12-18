import Foundation

/// Les textes des retraits de l'onglet Séance (issue #330) : le message d'une confirmation dit ce qui disparaît et que ça ne
/// se défait pas ; le bouton « Retirer » d'une série corrigée se dit avec son numéro.
extension TrainText {
    /// « Le bloc « 6 semaines, dès le lundi 5 janvier » est retiré du programme… » ; sans résumé, « Le bloc est retiré… ».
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

    /// « Retirer la série 2 » : le nom dit du bouton « Retirer » d'une série, dans la correction d'une séance.
    static func removeSetLabel(_ number: Int) -> String {
        String(localized: "Retirer la série \(number)", bundle: .module)
    }
}
