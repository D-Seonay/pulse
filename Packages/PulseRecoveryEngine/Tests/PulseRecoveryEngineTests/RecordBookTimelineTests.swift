import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Records beaten session by session (`RecordBook.Result.sessionRecords`): tiers from 1 to 12 reps and the gain over the
/// best result from before the session.
struct RecordBookTimelineTests {
    private let t0 = TestCalendar.day(2026, 11, 2)
    private let day1 = TestCalendar.day(2026, 10, 1)
    private let day2 = TestCalendar.day(2026, 10, 8)
    private let day3 = TestCalendar.day(2026, 10, 15)
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let pullUp = ExerciseReference.content(id: "pull-up")

    private func session(on date: Date, exercise: ExerciseReference? = nil, _ working: [(Double?, Int)],
                         warmups: [(Double, Int)] = []) -> WorkoutSession {
        let exercise = exercise ?? bench
        let allSets = warmups.map { (SetType.warmup, Optional($0.0), $0.1) } + working.map { (SetType.working, $0.0, $0.1) }
        let sets = allSets.enumerated().map { index, entry in
            WorkoutSet(order: index, exercise: exercise, exerciseName: "Développé couché", setType: entry.0,
                       actualWeightKg: entry.1, actualReps: entry.2)
        }
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Séance",
                              sets: sets, createdAt: date, updatedAt: date)
    }

    private func timeline(_ sessions: [WorkoutSession], kind: LoadKind = .external) -> [SessionRecords] {
        RecordBook.compute(sessions: sessions, loadKind: { _ in kind }, now: t0).sessionRecords
    }

    private func beaten(_ entry: SessionRecords?, _ criterion: RecordCriterion) -> BeatenCriterion? {
        entry?.beaten.first { $0.criterion == criterion }
    }

    @Test func tiersCountAtLeastTheirReps() {
        // 100 × 6 counts for 1, 3 and 5 reps, not for 8.
        let entries = timeline([session(on: day1, [(90, 5)]), session(on: day2, [(100, 6)])])
        let second = entries.first { $0.date == day2 }
        #expect(RecordBook.repTiers == [1, 3, 5, 8, 10, 12])
        for reps in [3, 5] {
            #expect(beaten(second, .weightAtReps(reps))?.value == 100)
            #expect(beaten(second, .weightAtReps(reps))?.previous == 90)
            #expect(beaten(second, .weightAtReps(reps))?.gain == 10)
        }
        #expect(beaten(second, .weightAtReps(8)) == nil)
        // The max load beaten at 100 kg already says « à 1 rep »: no duplicate tier 1.
        #expect(beaten(second, .maxWeight)?.value == 100)
        #expect(beaten(second, .weightAtReps(1)) == nil)
    }

    @Test func aFirstPassageAtATierIsNew() {
        let entries = timeline([session(on: day1, [(90, 5)]), session(on: day2, [(60, 12)])])
        let second = entries.first { $0.date == day2 }
        for reps in [8, 10, 12] {
            #expect(beaten(second, .weightAtReps(reps))?.value == 60)
            #expect(beaten(second, .weightAtReps(reps))?.previous == nil)
            #expect(beaten(second, .weightAtReps(reps))?.gain == nil)
        }
        #expect(beaten(second, .weightAtReps(5)) == nil)
        #expect(beaten(second, .maxWeight) == nil)
    }

    @Test func criteriaComeInTheirOrderWithTheMainOneFirst() {
        let entries = timeline([session(on: day1, [(90, 5)]), session(on: day2, [(100, 6)])])
        let criteria = entries.first { $0.date == day2 }?.beaten.map(\.criterion)
        #expect(criteria == [.maxWeight, .estimatedOneRepMax, .weightAtReps(3), .weightAtReps(5)])
    }

    @Test func theGainIsMeasuredAgainstTheBestBeforeTheSession() {
        let entries = timeline([session(on: day1, [(90, 5)]), session(on: day2, [(95, 5), (100, 5)])])
        let maxWeight = beaten(entries.first { $0.date == day2 }, .maxWeight)
        #expect(maxWeight?.value == 100)
        #expect(maxWeight?.previous == 90)
        #expect(maxWeight?.gain == 10)
    }

    @Test func equallingARecordIsNotBeatingIt() {
        let entries = timeline([session(on: day1, [(100, 5)]), session(on: day2, [(100, 5)])])
        #expect(entries.isEmpty)
    }

    @Test func theFirstSessionOfAnExerciseIsTheBaseline() {
        #expect(timeline([session(on: day1, [(100, 5)])]).isEmpty)
    }

    @Test func warmupsDoNotCount() {
        let entries = timeline([session(on: day1, [(90, 5)]), session(on: day2, [(80, 5)], warmups: [(110, 3)])])
        #expect(entries.isEmpty)
    }

    @Test func editingOrDeletingAPastSessionRecomputesTheTiers() {
        let first = session(on: day1, [(90, 5)])
        let second = session(on: day2, [(100, 5)])
        let third = session(on: day3, [(97.5, 5)])
        #expect(timeline([first, second, third]).allSatisfy { $0.date != day3 })

        // Without the second session, the third beats 90 kg.
        let withoutSecond = timeline([first, third]).first { $0.date == day3 }
        #expect(beaten(withoutSecond, .weightAtReps(5))?.value == 97.5)
        #expect(beaten(withoutSecond, .weightAtReps(5))?.previous == 90)

        // The second session corrected to 95 kg: the third beats 95 kg.
        var corrected = second
        corrected.sets[0].actualWeightKg = 95
        let afterEdit = timeline([first, corrected, third]).first { $0.date == day3 }
        #expect(beaten(afterEdit, .weightAtReps(5))?.previous == 95)
        #expect(beaten(afterEdit, .weightAtReps(5))?.gain == 2.5)
    }

    @Test func importedSessionsCountTheSameWay() {
        var imported = session(on: day1, [(90, 5)])
        imported.source = .hevy
        let entries = timeline([imported, session(on: day2, [(92.5, 5)])])
        #expect(beaten(entries.first, .weightAtReps(5))?.previous == 90)
    }

    @Test func bodyweightOnlyTracksRepsAtWeight() {
        let entries = timeline([
            session(on: day1, exercise: pullUp, [(nil, 8), (10, 5)]),
            session(on: day2, exercise: pullUp, [(nil, 10), (10, 6), (15, 4)])
        ], kind: .bodyweight)
        let second = entries.first
        #expect(second?.beaten.map(\.criterion) == [.repsAtWeight(0), .repsAtWeight(10)])
        #expect(beaten(second, .repsAtWeight(0))?.value == 10)
        #expect(beaten(second, .repsAtWeight(0))?.gain == 2)
        #expect(second?.exercise == pullUp)
        #expect(second?.exerciseName == "Développé couché")
    }

    @Test func entriesCarryTheSessionAndTheSet() {
        let first = session(on: day1, [(90, 5)])
        let second = session(on: day2, [(80, 5), (95, 3)])
        let entry = timeline([second, first]).first
        #expect(entry?.sessionID == second.id)
        #expect(entry?.date == day2)
        #expect(beaten(entry, .maxWeight)?.setID == second.sets[1].id)
        #expect(beaten(entry, .maxWeight)?.reps == 3)
    }
}
