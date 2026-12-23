import Testing
@testable import TrainFeature

/// Issue #330: the confirmations for « Retirer le bloc » and « Retirer l'objectif » say what disappears and that it cannot be
/// undone; the « Retirer » button of a corrected set is spoken with its number.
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
