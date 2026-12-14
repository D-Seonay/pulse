import PulseServices
import Testing

struct SupersetLabelTests {
    private typealias Fix = LiveFixtures

    @Test func membersGetTheirGroupLetterAndPlace() {
        #expect(SupersetLabel.labels(for: [nil, 3, 3, 3, nil, 7, 7]) == [nil, "A1", "A2", "A3", nil, "B1", "B2"])
    }

    @Test func aLoneMemberOrASplitGroupGetsNoLabelForTheLoneOne() {
        #expect(SupersetLabel.labels(for: [1, nil, 1, 1]) == [nil, nil, "A1", "A2"])
        #expect(SupersetLabel.labels(for: []) == [])
    }

    @Test func lettersRunOutIntoNumbers() {
        #expect(SupersetLabel.letter(0) == "A" && SupersetLabel.letter(25) == "Z" && SupersetLabel.letter(26) == "27")
    }

    @Test func aLiveSessionLabelsItsExercisesByID() {
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0, superset: 1), Fix.exercise(Fix.pecDeck, order: 1, superset: 1),
                           Fix.exercise(Fix.pullUp, order: 2, superset: 1), Fix.exercise(Fix.plank, order: 3, reps: 30...60)])
        let session = Fix.session(Fix.launch(day, nil))
        #expect(session.exercises.map { session.supersetLabel(of: $0.id) } == ["A1", "A2", "A3", nil])
    }

    @Test func blocksAreTheRunsOfAtLeastTwoMembers() {
        #expect(SupersetLabel.blocks(for: [nil, 3, 3, 3, nil, 7, 7]) == [1..<4, 5..<7])
        #expect(SupersetLabel.blocks(for: [1, nil, 1, 1]) == [2..<4])
    }

    @Test func aPlaceSaysWhereTheExerciseSitsAndWhatItPairsWith() {
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0, superset: 1), Fix.exercise(Fix.pecDeck, order: 1, superset: 1),
                           Fix.exercise(Fix.pullUp, order: 2, superset: 1), Fix.exercise(Fix.plank, order: 3, reps: 30...60)])
        let session = Fix.session(Fix.launch(day, nil))
        let names = session.exercises.map(\.name)
        let places = session.exercises.map { session.supersetPlace(of: $0.id) }
        #expect(places[0] == SupersetPlace(label: "A1", isFirst: true, isLast: false, partners: [names[1], names[2]]))
        #expect(places[1] == SupersetPlace(label: "A2", isFirst: false, isLast: false, partners: [names[0], names[2]]))
        #expect(places[2] == SupersetPlace(label: "A3", isFirst: false, isLast: true, partners: [names[0], names[1]]))
        #expect(places[3] == nil)
    }
}
