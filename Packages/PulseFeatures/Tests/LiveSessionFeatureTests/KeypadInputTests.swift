@testable import LiveSessionFeature
import PulseDomain
import Testing

@Test func keypadBuildsFrenchDecimalsAndSteps() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: 70)
    #expect(input.apply(.minus) == 67.5)
    input.start(with: nil)
    _ = input.apply(.digit(7)); _ = input.apply(.digit(2)); _ = input.apply(.comma); _ = input.apply(.comma)
    #expect(input.apply(.digit(5)) == 72.5)
    #expect(input.text == "72,5")
}

@Test func startingOnAValueShowsItAndTheFirstDigitReplacesIt() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: 67.5)
    #expect(input.text == "67,5")
    #expect(input.apply(.digit(8)) == 8)
    #expect(input.text == "8")
    #expect(input.apply(.digit(0)) == 80)
}

@Test func startingOnNothingShowsAnEmptyBuffer() {
    var input = KeypadInput(field: .reps, increment: 2.5)
    input.start(with: nil)
    #expect(input.text.isEmpty)
    #expect(input.apply(.next) == nil)
}

@Test func deletingErasesDigitByDigitUntilNothingIsLeft() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: 72.5)
    #expect(input.apply(.delete) == 72)
    #expect(input.text == "72,")
    #expect(input.apply(.delete) == 72)
    #expect(input.text == "72")
    #expect(input.apply(.delete) == 7)
    #expect(input.apply(.delete) == nil)
    #expect(input.apply(.delete) == nil)
    #expect(input.text.isEmpty)
}

@Test func weightKeepsTwoDecimalsAtMost() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: nil)
    for key: KeypadInput.Key in [.digit(6), .comma, .digit(2), .digit(5), .digit(9)] { _ = input.apply(key) }
    #expect(input.text == "6,25")
    #expect(input.apply(.digit(1)) == 6.25)
}

@Test func aLoneCommaStartsAtZero() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: nil)
    #expect(input.apply(.comma) == 0)
    #expect(input.text == "0,")
    #expect(input.apply(.digit(5)) == 0.5)
}

@Test func aLeadingZeroIsReplacedByTheNextDigit() {
    var input = KeypadInput(field: .reps, increment: 2.5)
    input.start(with: nil)
    _ = input.apply(.digit(0))
    #expect(input.apply(.digit(8)) == 8)
    #expect(input.text == "8")
}

@Test func repsAndSecondsTakeNoComma() {
    for (field, text) in [(KeypadField.Kind.reps, "1"), (.duration, "0:01")] {
        var input = KeypadInput(field: field, increment: 2.5)
        input.start(with: nil)
        _ = input.apply(.digit(1))
        #expect(input.apply(.comma) == 1)
        #expect(input.text == text)
    }
}

@Test func stepsRoundToAQuarterKilogramAndNeverGoBelowZero() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: 71.1)
    #expect(input.apply(.plus) == 73.5)
    input.start(with: 1)
    #expect(input.apply(.minus) == 0)
    #expect(input.text == "0")
    input.start(with: nil)
    #expect(input.apply(.plus) == 2.5)
    var fine = KeypadInput(field: .weight, increment: 0.5)
    fine.start(with: 20.1)
    #expect(fine.apply(.plus) == 20.5)
}

@Test func stepsApplyToTheBufferNotToThePreviousValue() {
    var input = KeypadInput(field: .weight, increment: 2.5)
    input.start(with: 70)
    _ = input.apply(.delete)
    _ = input.apply(.delete)
    #expect(input.apply(.digit(5)) == 5)
    #expect(input.apply(.plus) == 7.5)
}

@Test func repsStepByOneAndSecondsByFive() {
    var reps = KeypadInput(field: .reps, increment: 2.5)
    reps.start(with: 8)
    #expect(reps.apply(.plus) == 9)
    #expect(reps.apply(.minus) == 8)
    var seconds = KeypadInput(field: .duration, increment: 2.5)
    seconds.start(with: 30)
    #expect(seconds.apply(.plus) == 35)
}

@Test func digitsAreCappedSoNothingOverflows() {
    var input = KeypadInput(field: .reps, increment: 2.5)
    input.start(with: nil)
    for digit in 1...6 { _ = input.apply(.digit(digit)) }
    #expect(input.text == "123")
}

@Test func aCommaOnRepsOrSecondsKeepsTheValueThatWaitsToBeReplaced() {
    for (field, text) in [(KeypadField.Kind.reps, "8"), (.duration, "0:08")] {
        var input = KeypadInput(field: field, increment: 2.5)
        input.start(with: 8)
        #expect(input.apply(.comma) == 8)
        #expect(input.text == text)
        #expect(input.apply(.digit(5)) == 5)
    }
}

// MARK: - Durée (issue #153)

@Test func aDurationFillsFromTheRightAndPlacesItsColon() {
    // Comme un minuteur : 1, 3, 0 donnent 1:30, soit 90 secondes.
    var input = KeypadInput(field: .duration, increment: 2.5)
    input.start(with: nil)
    #expect(input.apply(.digit(1)) == 1)
    #expect(input.text == "0:01")
    #expect(input.apply(.digit(3)) == 13)
    #expect(input.text == "0:13")
    #expect(input.apply(.digit(0)) == 90)
    #expect(input.text == "1:30")
    #expect(input.apply(.digit(0)) == 780)
    #expect(input.text == "13:00")
    // Quatre chiffres au plus : 99:59.
    #expect(input.apply(.digit(5)) == 780)
    #expect(input.text == "13:00")
}

@Test func aDurationOpensOnItsMinutesAndSeconds() {
    var input = KeypadInput(field: .duration, increment: 2.5)
    input.start(with: 90)
    #expect(input.text == "1:30")
    #expect(input.apply(.digit(4)) == 4)
    #expect(input.text == "0:04")
}

@Test func deletingADurationTakesBackItsLastDigit() {
    var input = KeypadInput(field: .duration, increment: 2.5)
    input.start(with: 90)
    #expect(input.apply(.delete) == 13)
    #expect(input.text == "0:13")
    #expect(input.apply(.delete) == 1)
    #expect(input.apply(.delete) == nil)
    #expect(input.text.isEmpty)
}

@Test func secondsTypedPastFiftyNineStillCount() {
    // « 90 » tapé d'un trait se lit 90 secondes, comme sur un micro-ondes ; affiché 1:30 une fois le champ fermé.
    var input = KeypadInput(field: .duration, increment: 2.5)
    input.start(with: nil)
    _ = input.apply(.digit(9))
    #expect(input.apply(.digit(0)) == 90)
    #expect(input.text == "0:90")
    #expect(KeypadInput.durationText(seconds: 90) == "1:30")
}

@Test func aLeadingZeroOnADurationIsIgnored() {
    var input = KeypadInput(field: .duration, increment: 2.5)
    input.start(with: nil)
    #expect(input.apply(.digit(0)) == nil)
    #expect(input.text.isEmpty)
    #expect(input.apply(.digit(5)) == 5)
    #expect(input.text == "0:05")
}

@Test func durationStepsKeepMinutesAndSeconds() {
    var input = KeypadInput(field: .duration, increment: 2.5)
    input.start(with: 58)
    #expect(input.apply(.plus) == 63)
    #expect(input.text == "1:03")
    input.start(with: 3)
    #expect(input.apply(.minus) == 0)
    #expect(input.text == "0:00")
}

@Test func aDurationTextReadsBackItsSeconds() {
    #expect(KeypadInput.durationSeconds("1:30") == 90)
    #expect(KeypadInput.durationSeconds("0:90") == 90)
    #expect(KeypadInput.durationSeconds("45") == 45)
    #expect(KeypadInput.durationSeconds("") == nil)
    #expect(KeypadInput.durationText(seconds: 5) == "0:05")
    #expect(KeypadInput.durationText(seconds: 3_600) == "60:00")
}

// MARK: Livres

private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)

@Test func inPoundsTheBufferOpensOnTheDisplayedWeightAndCommitsKilograms() {
    var input = KeypadInput(field: .weight, increment: 2.5, units: pounds)
    // 135 lb stockées en kilos, puis arrondies au centième de kilo : le champ s'ouvre sur « 135 ».
    input.start(with: 61.23)
    #expect(input.text == "135")
    for key: KeypadInput.Key in [.digit(1), .digit(4), .digit(0)] { _ = input.apply(key) }
    #expect(input.text == "140")
    #expect(input.displayedValue == 140)
    #expect(abs((input.value ?? 0) - pounds.kilograms(displayed: 140)) < 0.000_001)
}

@Test func inPoundsTheStepIsTheIncrementInPounds() {
    // Un incrément de 5 lb fait un pas de 5 lb ; un incrément resté à 2,5 kg, un pas de 5,5 lb (ce que le moteur ajoute).
    #expect(KeypadInput(field: .weight, increment: 2.5, units: pounds).displayedStep == 5.5)
    var input = KeypadInput(field: .weight, increment: pounds.kilograms(displayed: 5), units: pounds)
    #expect(input.displayedStep == 5)
    input.start(with: pounds.kilograms(displayed: 135))
    let stepped = input.apply(.plus)
    #expect(input.text == "140")
    #expect(abs((stepped ?? 0) - pounds.kilograms(displayed: 140)) < 0.000_001)
    _ = input.apply(.minus)
    _ = input.apply(.minus)
    #expect(input.text == "130")
    // Un incrément réglé en livres revient rond.
    let tenPounds = KeypadInput(field: .weight, increment: pounds.kilograms(displayed: 10), units: pounds)
    #expect(tenPounds.displayedStep == 10)
    // Les répétitions ne changent pas d'unité.
    #expect(KeypadInput(field: .reps, increment: 2.5, units: pounds).displayedStep == 1)
}
