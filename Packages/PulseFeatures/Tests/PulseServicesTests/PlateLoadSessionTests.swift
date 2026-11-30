import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// Le ±2,5 kg du calculateur (spec M4 §19.2) ; la barre et les disques sont dans `ExerciseSettingsSessionTests`.
struct PlateLoadSessionTests {
    private typealias Fix = LiveFixtures
    private let flatBench = [Fix.done(Fix.bench, 60, 10), Fix.done(Fix.bench, 60, 9), Fix.done(Fix.bench, 60, 8)]

    @Test func theRemainingWorkingSetsTakeTheNewLoad() {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil), history: [Fix.bench: flatBench])
        let bench = session.exercises[0]
        session.applyStructure(.validate(exercise: bench.id, set: bench.sets[0].id), now: .t0)
        session.applyStructure(.setRemainingLoad(exercise: bench.id, weightKg: 62.5), now: .t0)
        let sets = session.exercises[0].sets
        // La série validée garde sa charge ; les deux suivantes passent à 62,5 kg, marquées modifiées.
        #expect(sets.map(\.weightKg) == [60, 62.5, 62.5])
        #expect(sets.map(\.isEdited) == [false, true, true])
        session.applyStructure(.setRemainingLoad(exercise: bench.id, weightKg: -5), now: .t0)
        #expect(session.exercises[0].sets.map(\.weightKg) == [60, 62.5, 62.5])
    }

    @Test func theWarmUpFollowsTheNewLoad() {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil), history: [Fix.bench: flatBench],
                                  warmups: true)
        let bench = session.exercises[0]
        session.applyStructure(.setRemainingLoad(exercise: bench.id, weightKg: 100), now: .t0)
        #expect(session.exercises[0].sets.filter { $0.setType == .warmup }.map(\.weightKg) == [20, 60, 80])
    }
}
