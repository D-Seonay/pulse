import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// Le calcul du son des records : la série validée bat-elle un record de son exercice, avec la règle du récap ?
struct ActiveSessionRecordCheckTests {
    private static let bench = LiveFixtures.bench
    private static let day = TestClock.date("2026-10-26T08:00")
    private static let today = TestClock.date("2026-11-02T08:00")

    private static func session(_ sets: [WorkoutSet], at date: Date) -> WorkoutSession {
        WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Push",
                       sets: sets.enumerated().map { index, set in
                           var ordered = set
                           ordered.order = index
                           return ordered
                       }, createdAt: date, updatedAt: date)
    }

    private static let history = [session(LiveFixtures.rampingBench, at: day)]

    private static func beats(_ set: WorkoutSet, before: [WorkoutSet] = [], history: [WorkoutSession] = history) -> Bool {
        ActiveSessionService.beatsRecord(set: set.id, of: bench, loadKind: .external,
                                         draft: session(before + [set], at: today), history: history)
    }

    @Test func aHeavierSetIsARecord() {
        #expect(Self.beats(LiveFixtures.done(Self.bench, 72.5, 3)))
    }

    @Test func moreRepsAtAKnownWeightIsARecord() {
        #expect(Self.beats(LiveFixtures.done(Self.bench, 70, 6)))
    }

    @Test func aLighterSetIsNot() {
        #expect(!Self.beats(LiveFixtures.done(Self.bench, 65, 5)))
        #expect(!Self.beats(LiveFixtures.done(Self.bench, 70, 5)))
    }

    @Test func aWarmupNeverIs() {
        var warmup = LiveFixtures.done(Self.bench, 90, 5)
        warmup.setType = .warmup
        #expect(!Self.beats(warmup))
    }

    @Test func theFirstSessionOfAnExerciseFoundsItsRecordsWithoutBeatingThem() {
        #expect(!Self.beats(LiveFixtures.done(Self.bench, 90, 5), history: []))
    }

    /// Une série qui n'égale que la meilleure de la séance ne sonne pas une deuxième fois.
    @Test func matchingAnEarlierSetOfTheSessionIsNot() {
        let first = LiveFixtures.done(Self.bench, 75, 5)
        #expect(!Self.beats(LiveFixtures.done(Self.bench, 75, 5), before: [first]))
        #expect(Self.beats(LiveFixtures.done(Self.bench, 77.5, 5), before: [first]))
    }

    @Test func otherExercisesDoNotCount() {
        let other = LiveFixtures.done(.content(id: "pec-deck-machine"), 100, 12)
        #expect(!Self.beats(LiveFixtures.done(Self.bench, 65, 5), before: [other]))
    }
}
