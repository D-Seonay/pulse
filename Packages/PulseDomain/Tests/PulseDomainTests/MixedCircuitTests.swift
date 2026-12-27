import Foundation
@testable import PulseDomain
import Testing

@Suite("Mixed circuit")
struct MixedCircuitTests {
    private static let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: "running", target: .meters(1_000)),
        MixedStep(exerciseID: "ski-erg", target: .meters(1_000))
    ])

    @Test("the sequence repeats the steps round by round")
    func sequenceRepeatsStepsRoundMajor() {
        let pairs = Self.circuit.sequence.map { ($0.round, $0.index) }
        #expect(pairs.count == 4)
        #expect(pairs[0] == (1, 0) && pairs[1] == (1, 1) && pairs[2] == (2, 0) && pairs[3] == (2, 1))
    }

    @Test("run metres sum the run steps over all rounds")
    func runMetersSumsRunStepsOverRounds() {
        #expect(Self.circuit.runMeters == 2_000)
    }

    @Test("the estimate is 6 minutes per run kilometre and 4 per station")
    func estimatedMinutesForTheSimulation() {
        let run = MixedStep(exerciseID: "running", target: .meters(1_000))
        let station = MixedStep(exerciseID: "skierg", target: .meters(1_000))
        let simulation = MixedCircuit(rounds: 8, steps: [run, station])
        #expect(simulation.runMeters == 8_000)
        #expect(simulation.estimatedMinutes == 80)
        // 1.5 km × 6 = 9, plus 1 station × 4 = 13.
        #expect(MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: "running", target: .meters(1_500)), station])
            .estimatedMinutes == 13)
    }

    @Test("a target decodes from a single key")
    func targetDecodesFromOneKey() throws {
        let json = Data(#"{"exercise":"wall-ball","target":{"reps":100},"loadKg":6}"#.utf8)
        let step = try JSONDecoder().decode(MixedStep.self, from: json)
        #expect(step == MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 6))
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(MixedStep.self, from: Data(#"{"exercise":"x","target":{}}"#.utf8))
        }
    }

    @Test("a template day without a circuit decodes as before")
    func templateDayWithoutCircuitDecodesAsBefore() throws {
        let json = Data(#"{"id":"d1","name":{"fr":"Haut"},"kind":"strength","exercises":[]}"#.utf8)
        let day = try JSONDecoder().decode(TemplateDay.self, from: json)
        #expect(day.mixedCircuit == nil)
    }

    @Test("a program from a template copies the circuit")
    func programFromTemplateCopiesTheCircuit() {
        let day = TemplateDay(id: "d1", name: LocalizedText(fr: "Hyrox"), kind: .strength, mixedCircuit: Self.circuit)
        let template = ProgramTemplate(id: "t", name: LocalizedText(fr: "T"), summary: LocalizedText(fr: "S"),
                                       recommendedFor: TemplateRecommendation(focus: .balanced, daysPerWeek: [1]),
                                       sessionsPerWeek: 1, days: [day], suggestedWeek: ["d1", nil, nil, nil, nil, nil, nil])
        let program = Program(template: template, now: Date(timeIntervalSince1970: 0))
        #expect(program.days[0].mixedCircuit == Self.circuit)
        #expect(program.days[0].isMixed)
    }

    @Test("withLoad changes only that step")
    func withLoadChangesOnlyThatStep() {
        let updated = Self.circuit.withLoad(40, forStepAt: 1)
        #expect(updated.steps[1].loadKg == 40)
        #expect(updated.steps[0] == Self.circuit.steps[0])
        #expect(updated.rounds == Self.circuit.rounds)
        #expect(Self.circuit.withLoad(nil, forStepAt: 9) == Self.circuit)
    }
}
