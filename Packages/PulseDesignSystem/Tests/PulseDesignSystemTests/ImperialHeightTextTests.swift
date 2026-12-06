import Foundation
import PulseDomain
import PulseLocaleTesting
import Testing

@testable import PulseDesignSystem

/// La saisie de la taille en pieds et pouces (issue #195) : les choix des deux menus et ce que VoiceOver en dit.
@Suite("Taille en pieds et pouces")
struct ImperialHeightTextTests {
    @Test("les choix affichés : « 5 pi », « 11 po »")
    func visibleChoices() {
        #expect(ImperialHeightText.feet(5) == "5 pi")
        #expect(ImperialHeightText.inches(11) == "11 po")
        #expect(ImperialHeightText.inches(0) == "0 po")
    }

    @Test("les étiquettes et les valeurs dites, sans abréviation")
    func spoken() {
        #expect(ImperialHeightText.feetLabel(title: "Taille") == "Taille, en pieds")
        #expect(ImperialHeightText.inchesLabel(title: "Taille") == "Taille, en pouces")
        #expect(ImperialHeightText.spokenFeet(5) == "5 pieds")
        #expect(ImperialHeightText.spokenFeet(1) == "1 pied")
        #expect(ImperialHeightText.spokenFeet(nil) == "Non renseignée")
        #expect(ImperialHeightText.spokenInches(11) == "11 pouces")
        #expect(ImperialHeightText.spokenInches(1) == "1 pouce")
        #expect(ImperialHeightText.spokenInches(0) == "0 pouce")
    }

    @Test("en anglais : ft, in, feet, inches")
    func english() {
        AppLanguage.inEnglish {
            #expect(ImperialHeightText.feet(5) == "5 ft")
            #expect(ImperialHeightText.inches(11) == "11 in")
            #expect(ImperialHeightText.feetLabel(title: "Height") == "Height, in feet")
            #expect(ImperialHeightText.inchesLabel(title: "Height") == "Height, in inches")
            #expect(ImperialHeightText.spokenFeet(5) == "5 feet")
            #expect(ImperialHeightText.spokenFeet(1) == "1 foot")
            #expect(ImperialHeightText.spokenFeet(nil) == "Not set")
            #expect(ImperialHeightText.spokenInches(1) == "1 inch")
            #expect(ImperialHeightText.spokenInches(0) == "0 inches")
        }
    }

    @Test("les pieds proposés : de 3 à 8, plus la valeur stockée si elle en sort")
    func feetChoices() {
        #expect(ImperialHeightText.feetChoices(current: nil) == [3, 4, 5, 6, 7, 8])
        #expect(ImperialHeightText.feetChoices(current: 5) == [3, 4, 5, 6, 7, 8])
        #expect(ImperialHeightText.feetChoices(current: 2) == [2, 3, 4, 5, 6, 7, 8])
        #expect(ImperialHeightText.feetChoices(current: 9) == [3, 4, 5, 6, 7, 8, 9])
    }
}
