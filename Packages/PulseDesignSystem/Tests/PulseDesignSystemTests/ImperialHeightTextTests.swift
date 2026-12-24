import Foundation
import PulseDomain
import PulseLocaleTesting
import Testing

@testable import PulseDesignSystem

/// Height input in feet and inches (issue #195): the choices of the two menus and what VoiceOver says about them.
@Suite("Height in feet and inches")
struct ImperialHeightTextTests {
    @Test("the displayed choices: « 5 pi », « 11 po »")
    func visibleChoices() {
        #expect(ImperialHeightText.feet(5) == "5 pi")
        #expect(ImperialHeightText.inches(11) == "11 po")
        #expect(ImperialHeightText.inches(0) == "0 po")
    }

    @Test("the labels and the spoken values, without abbreviations")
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

    @Test("the offered feet: from 3 to 8, plus the stored value if it falls outside")
    func feetChoices() {
        #expect(ImperialHeightText.feetChoices(current: nil) == [3, 4, 5, 6, 7, 8])
        #expect(ImperialHeightText.feetChoices(current: 5) == [3, 4, 5, 6, 7, 8])
        #expect(ImperialHeightText.feetChoices(current: 2) == [2, 3, 4, 5, 6, 7, 8])
        #expect(ImperialHeightText.feetChoices(current: 9) == [3, 4, 5, 6, 7, 8, 9])
    }
}
