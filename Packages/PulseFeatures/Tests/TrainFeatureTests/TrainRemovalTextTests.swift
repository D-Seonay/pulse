import Testing
@testable import TrainFeature

/// Issue #330 : les confirmations de « Retirer le bloc » et « Retirer l'objectif » disent ce qui disparaît et que ça ne se
/// défait pas ; le bouton « Retirer » d'une série corrigée se dit avec son numéro.
@Suite struct TrainRemovalTextTests {
    @Test func theBlockMessageNamesTheBlock() {
        #expect(TrainText.blockRemovalMessage("6 semaines, dès le lundi 5 janvier")
            == "Le bloc « 6 semaines, dès le lundi 5 janvier » est retiré du programme, avec ses semaines prévues. Ça ne se défait pas.")
        #expect(TrainText.blockRemovalMessage(nil)
            == "Le bloc est retiré du programme, avec ses semaines prévues. Ça ne se défait pas.")
    }

    @Test func theGoalMessageNamesTheGoal() {
        #expect(TrainText.goalRemovalMessage("100 kg × 5") == "L'objectif « 100 kg × 5 » est effacé de cet exercice. Ça ne se défait pas.")
    }

    @Test func theSetRemoveButtonSaysItsNumber() {
        #expect(TrainText.removeSetLabel(2) == "Retirer la série 2")
    }
}
