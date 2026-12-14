@testable import CheckInFeature
import Testing

/// L'échelle du check-in : cinq cases numérotées sur une ligne, les mots aux deux bouts et pour la réponse choisie.
struct CheckInScaleTests {
    @Test func everyQuestionNumbersItsAnswersFromOneToFive() {
        for question in CheckInQuestion.allCases {
            #expect(question.scale.map(\.number) == ["1", "2", "3", "4", "5"])
            #expect(question.scale.map(\.value) == [0, 1, 2, 3, 4])
        }
    }

    @Test func eachStepKeepsItsWordForVoiceOver() {
        #expect(CheckInQuestion.sleep.scale.map(\.label) == ["Mauvais", "Moyen", "Correct", "Bon", "Excellent"])
    }

    @Test func theEndsOfAScaleAreItsWorstAndBestAnswers() {
        #expect(CheckInQuestion.sleep.scaleEnds.worst == "Mauvais" && CheckInQuestion.sleep.scaleEnds.best == "Excellent")
        #expect(CheckInQuestion.pain.scaleEnds.worst == "Douleur aiguë" && CheckInQuestion.pain.scaleEnds.best == "Aucune")
        #expect(CheckInQuestion.motivation.scaleEnds.worst == "Zéro" && CheckInQuestion.motivation.scaleEnds.best == "À fond")
    }

    @Test func theChosenAnswerIsNamedInWords() {
        #expect(CheckInQuestion.motivation.label(for: 3) == "Bonne")
        #expect(CheckInQuestion.pain.label(for: 0) == "Douleur aiguë")
    }

    @Test func noAnswerOrAnUnknownValueHasNoWord() {
        #expect(CheckInQuestion.sleep.label(for: nil) == nil)
        #expect(CheckInQuestion.sleep.label(for: 9) == nil)
    }
}
