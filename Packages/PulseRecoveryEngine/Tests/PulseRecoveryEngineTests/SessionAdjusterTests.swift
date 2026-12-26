import Foundation
import PulseDomain
import PulseLocaleTesting
@testable import PulseRecoveryEngine
import Testing

struct SessionAdjusterTests {
    private struct PushSpec {
        var id: String
        var sets: Int
        var rest: Int
        var group: Int?
    }

    /// Strength day built by hand: each exercise has a stable identity, to compare two days with `==`.
    private func strengthDay(_ specs: [(sets: Int, group: Int?)], rpe: Double = 8, rest: Int = 90) -> RoutineDay {
        let exercises = specs.enumerated().map { index, spec in
            RoutineExercise(id: UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012d", index))") ?? UUID(),
                            order: index, exercise: .content(id: "exercise-\(index)"), sets: spec.sets, repsMin: 8, repsMax: 12,
                            targetRPE: rpe, restSeconds: rest, supersetGroup: spec.group)
        }
        return RoutineDay(id: UUID(), order: 0, name: "Test", kind: .strength, exercises: exercises)
    }

    /// The Push of PPL 3: 19 sets, a superset (triceps + wrist), all at RPE `rpe`.
    private func push(rpe: Double = 8) -> RoutineDay {
        let specs = [
            PushSpec(id: "bench-press-barbell", sets: 4, rest: 120, group: nil),
            PushSpec(id: "chest-press-machine", sets: 3, rest: 90, group: nil),
            PushSpec(id: "pec-deck-machine", sets: 3, rest: 60, group: nil),
            PushSpec(id: "triceps-pushdown-cable", sets: 3, rest: 60, group: 1),
            PushSpec(id: "wrist-curl-cable", sets: 3, rest: 60, group: 1),
            PushSpec(id: "crunch-machine", sets: 3, rest: 60, group: nil)
        ]
        let exercises = specs.enumerated().map { index, spec in
            RoutineExercise(id: UUID(uuidString: "11111111-0000-0000-0000-\(String(format: "%012d", index))") ?? UUID(),
                            order: index, exercise: .content(id: spec.id), sets: spec.sets, repsMin: 8, repsMax: 12,
                            targetRPE: rpe, restSeconds: spec.rest, supersetGroup: spec.group)
        }
        return RoutineDay(id: UUID(), order: 0, name: "Push", kind: .strength, exercises: exercises)
    }

    /// Push of 6 exercises at 3 sets (18 sets): the bench press has a range per set, the others do not.
    private func pushWithSetTargets() -> RoutineDay {
        let ids = ["bench-press-barbell", "chest-press-machine", "pec-deck-machine", "triceps-pushdown-cable", "wrist-curl-cable",
                   "crunch-machine"]
        let exercises = ids.enumerated().map { index, id in
            RoutineExercise(order: index, exercise: .content(id: id), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90,
                            setTargets: index == 0 ? [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 4, repsMax: 6),
                                                      SetTarget(repsMin: 4, repsMax: 6)] : nil)
        }
        return RoutineDay(id: UUID(), order: 0, name: "Push", kind: .strength, exercises: exercises)
    }

    private func runDay(_ type: RunType) -> RoutineDay {
        RoutineDay(id: UUID(), order: 1, name: "Course", kind: .run, runType: type, runTargetMinutes: 40)
    }

    @Test func optimalChangesNothing() {
        let day = push()
        let adjusted = SessionAdjuster.adjust(day, category: .optimal)
        #expect(adjusted.day == day)
        #expect(adjusted.adjustments.isEmpty)
        #expect(adjusted.removedSets == 0)
        #expect(!adjusted.isVolumeReduced)
        #expect(!adjusted.isReplacedByMobility)
    }

    @Test func normalAddsFifteenSeconds() {
        let day = push()
        let adjusted = SessionAdjuster.adjust(day, category: .normal)
        #expect(adjusted.day.exercises.map(\.restSeconds) == [135, 105, 75, 75, 75, 75])
        #expect(adjusted.day.exercises.map(\.sets) == day.exercises.map(\.sets))
        #expect(adjusted.day.exercises.map(\.id) == day.exercises.map(\.id))
        #expect(adjusted.adjustments == [SessionAdjustment(kind: .rest, reason: "Repos rallongés de 15 secondes", value: 15)])
    }

    @Test func moderateFatigueOnPush() {
        let day = push()
        let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
        #expect(adjusted.day.exercises.map(\.sets) == [3, 2, 2, 3, 3, 2])
        #expect(adjusted.removedSets == 4)
        #expect(adjusted.isVolumeReduced)
        #expect(adjusted.day.exercises.allSatisfy { $0.targetRPE == 7.5 })
        #expect(adjusted.day.exercises.map(\.restSeconds) == [165, 135, 105, 105, 105, 105])
        #expect(adjusted.day.exercises.map(\.id) == day.exercises.map(\.id))
        #expect(adjusted.day.exercises.map(\.order) == day.exercises.map(\.order))
        #expect(adjusted.day.exercises.map(\.exercise) == day.exercises.map(\.exercise))
        #expect(adjusted.adjustments == [
            SessionAdjustment(kind: .volume, reason: "Volume réduit de 19 à 15 séries", value: -4),
            SessionAdjustment(kind: .rpeCap, reason: "Effort plafonné à RPE 7,5", value: 7.5),
            SessionAdjustment(kind: .rest, reason: "Repos rallongés de 45 secondes", value: 45)
        ])
    }

    @Test func fatigueRemovesTheLastPerSetTargets() {
        let adjusted = SessionAdjuster.adjust(pushWithSetTargets(), category: .moderateFatigue)
        let bench = adjusted.day.exercises[0]
        #expect(bench.sets == 2)
        #expect(bench.setTargets == [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 4, repsMax: 6)])
        #expect(adjusted.day.exercises.allSatisfy { $0.setTargets == nil || $0.setTargets?.count == $0.sets })
    }

    @Test func supersetLosesSetsTogether() {
        let day = strengthDay([(4, 1), (4, 1), (2, nil)])
        let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
        #expect(adjusted.day.exercises.map(\.sets) == [3, 3, 2])
        #expect(adjusted.removedSets == 2)
    }

    @Test func supersetSkippedWhenOneSetIsLeft() {
        let day = strengthDay([(3, 1), (3, 1), (1, nil)])
        let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
        #expect(adjusted.day.exercises.map(\.sets) == [3, 3, 1])
        #expect(adjusted.removedSets == 0)
        #expect(!adjusted.adjustments.contains { $0.kind == .volume })
    }

    @Test func volumeLoopsOverRounds() {
        let day = strengthDay([(6, nil), (1, nil), (1, nil)])
        let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
        #expect(adjusted.day.exercises.map(\.sets) == [4, 1, 1])
        #expect(adjusted.removedSets == 2)
    }

    @Test func capOnlyWhenItLowersATarget() {
        let adjusted = SessionAdjuster.adjust(push(rpe: 7), category: .moderateFatigue)
        #expect(adjusted.adjustments.map(\.kind) == [.volume, .rest])
        #expect(adjusted.day.exercises.allSatisfy { $0.targetRPE == 7 })
    }

    @Test func overreachedStrengthProposesMobility() {
        let day = push()
        let adjusted = SessionAdjuster.adjust(day, category: .overreached)
        #expect(adjusted.day == day)
        #expect(adjusted.removedSets == 0)
        #expect(adjusted.isReplacedByMobility)
        #expect(adjusted.adjustments == [
            SessionAdjustment(kind: .replaceWithMobility, reason: "Séance remplacée par 20 min de mobilité ou du repos, au choix",
                              value: 20)
        ])
    }

    @Test func guidedIntervalsLoseRepetitionsUnderModerateFatigue() throws {
        var day = runDay(.intervals)
        day.runIntervals = IntervalWorkout(warmupMinutes: 10, repetitions: 8, effort: .meters(400), recoverySeconds: 90,
                                           cooldownMinutes: 10)
        let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
        #expect(adjusted.adjustments == [
            SessionAdjustment(kind: .lighterIntervals, reason: "Fractionné allégé : 6 répétitions au lieu de 8", value: -2)
        ])
        let intervals = try #require(adjusted.day.runIntervals)
        #expect(intervals.repetitions == 6)
        #expect(intervals.effort == .meters(400) && intervals.recoverySeconds == 90)
        #expect(adjusted.day.runType == .intervals)
        #expect(adjusted.removedSets == 0)
    }

    @Test func guidedIntervalsAlwaysLoseAtLeastOneRepetition() {
        let cases = [(2, 1), (3, 2), (5, 4), (6, 5), (10, 8)]
        for (before, after) in cases {
            var day = runDay(.intervals)
            day.runIntervals = IntervalWorkout(warmupMinutes: 0, repetitions: before, effort: .seconds(60), recoverySeconds: 60,
                                               cooldownMinutes: 0)
            #expect(SessionAdjuster.adjust(day, category: .moderateFatigue).day.runIntervals?.repetitions == after)
        }
    }

    @Test func singleRepetitionOrUnguidedIntervalsAreSwappedForEasy() {
        var single = runDay(.intervals)
        single.runIntervals = IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .seconds(1_200), recoverySeconds: 0,
                                              cooldownMinutes: 10)
        #expect(SessionAdjuster.adjust(single, category: .moderateFatigue).adjustments.map(\.kind) == [.swapIntervalsForEasy])
        #expect(SessionAdjuster.adjust(runDay(.intervals), category: .moderateFatigue).adjustments.map(\.kind)
            == [.swapIntervalsForEasy])
    }

    /// A guided intervals session with a single repetition has no goal: the easy run takes its estimated duration, a distance
    /// effort counted at 6 min/km.
    @Test func singleGuidedRepetitionBecomesAnEasyRunOfTheEstimatedDuration() {
        var timed = RoutineDay(id: UUID(), order: 1, name: "Fractionné", kind: .run, runType: .intervals)
        timed.runIntervals = IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .seconds(1_200), recoverySeconds: 0,
                                             cooldownMinutes: 10)
        let swapped = SessionAdjuster.adjust(timed, category: .moderateFatigue)
        #expect(swapped.adjustments == [
            SessionAdjustment(kind: .swapIntervalsForEasy, reason: "Fractionné remplacé par une sortie facile de 40 min", value: 40)
        ])
        #expect(swapped.day == timed)
        var distance = timed
        distance.runIntervals = IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .meters(2_000), recoverySeconds: 0,
                                                cooldownMinutes: 10)
        #expect(SessionAdjuster.adjust(distance, category: .moderateFatigue).adjustments.first?.value == 32)
    }

    @Test func guidedIntervalsStayIntactOutsideModerateFatigue() {
        var day = runDay(.intervals)
        day.runIntervals = .standard
        #expect(SessionAdjuster.adjust(day, category: .normal).day == day)
        #expect(SessionAdjuster.adjust(day, category: .optimal).adjustments.isEmpty)
        #expect(SessionAdjuster.adjust(day, category: .overreached).adjustments.map(\.kind) == [.suggestRest])
    }

    @Test func runDays() {
        let intervals = runDay(.intervals)
        let swapped = SessionAdjuster.adjust(intervals, category: .moderateFatigue)
        #expect(swapped.adjustments == [
            SessionAdjustment(kind: .swapIntervalsForEasy, reason: "Fractionné remplacé par une sortie facile")
        ])
        #expect(swapped.day == intervals)
        #expect(SessionAdjuster.adjust(runDay(.easy), category: .moderateFatigue).adjustments.isEmpty)

        let tired = runDay(.long)
        let rest = SessionAdjuster.adjust(tired, category: .overreached)
        #expect(rest.adjustments == [SessionAdjustment(kind: .suggestRest, reason: "Repos conseillé plutôt que la course")])
        #expect(rest.day == tired)
        #expect(!rest.isReplacedByMobility)
        #expect(SessionAdjuster.adjust(tired, category: .normal).adjustments.isEmpty)
        #expect(SessionAdjuster.adjust(tired, category: .optimal).adjustments.isEmpty)
    }

    private func longRun(minutes: Int? = nil, km: Double? = nil) -> RoutineDay {
        RoutineDay(id: UUID(), order: 2, name: "Sortie longue", kind: .run, runType: .long, runTargetMinutes: minutes, runTargetKm: km)
    }

    @Test func longRunIsShortenedByTwentyPercentUnderModerateFatigue() throws {
        let day = longRun(minutes: 60)
        let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
        #expect(adjusted.adjustments == [
            SessionAdjustment(kind: .shorterRun, reason: "Sortie longue raccourcie : 50 min au lieu de 60", value: 50)
        ])
        #expect(adjusted.day.runTargetMinutes == 50)
        #expect(adjusted.day.runType == .long && adjusted.day.id == day.id)
        #expect(adjusted.removedSets == 0 && !adjusted.isReplacedByMobility)
    }

    @Test func shorterLongRunRoundsMinutesToFiveAndKilometresToHalf() {
        let minutes = [(90, 70), (75, 60), (100, 80), (40, 30), (35, 30)]
        for (before, after) in minutes {
            #expect(SessionAdjuster.adjust(longRun(minutes: before), category: .moderateFatigue).day.runTargetMinutes == after)
        }
        let kilometres = [(15.0, 12.0), (18.0, 14.5), (21.1, 17.0), (8.0, 6.5), (6.0, 5.0)]
        for (before, after) in kilometres {
            #expect(SessionAdjuster.adjust(longRun(km: before), category: .moderateFatigue).day.runTargetKm == after)
        }
        let distance = SessionAdjuster.adjust(longRun(km: 15), category: .moderateFatigue)
        #expect(distance.adjustments == [
            SessionAdjustment(kind: .shorterRun, reason: "Sortie longue raccourcie : 12 km au lieu de 15 km", value: 12)
        ])
    }

    @Test func shorterLongRunShortensBothTargetsTogether() {
        let adjusted = SessionAdjuster.adjust(longRun(minutes: 75, km: 12.5), category: .moderateFatigue)
        #expect(adjusted.day.runTargetMinutes == 60 && adjusted.day.runTargetKm == 10)
        #expect(adjusted.adjustments == [
            SessionAdjustment(kind: .shorterRun, reason: "Sortie longue raccourcie : 60 min au lieu de 75, 10 km au lieu de 12,5 km",
                              value: 60)
        ])
    }

    @Test func longRunAtTheFloorOrWithoutTargetStaysAsPlanned() {
        for day in [longRun(minutes: 30), longRun(minutes: 20), longRun(km: 5), longRun()] {
            let adjusted = SessionAdjuster.adjust(day, category: .moderateFatigue)
            #expect(adjusted.adjustments.isEmpty)
            #expect(adjusted.day == day)
        }
    }

    @Test func otherCategoriesAndRunTypesKeepTheirRules() {
        let day = longRun(minutes: 60)
        #expect(SessionAdjuster.adjust(day, category: .optimal).day == day)
        #expect(SessionAdjuster.adjust(day, category: .normal).adjustments.isEmpty)
        #expect(SessionAdjuster.adjust(day, category: .overreached).adjustments.map(\.kind) == [.suggestRest])
        var easy = day
        easy.runType = .easy
        #expect(SessionAdjuster.adjust(easy, category: .moderateFatigue).adjustments.isEmpty)
    }

    @Test func shorterLongRunReasonReadsInEnglishInKilometresOrMiles() {
        func reason(_ system: Locale.MeasurementSystem) -> String? {
            AppLanguage.inEnglish {
                PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: system, locale: AppLanguage.english)) {
                    SessionAdjuster.adjust(longRun(minutes: 60, km: 15), category: .moderateFatigue).adjustments.first?.reason
                }
            }
        }
        #expect(reason(.metric) == "Shorter long run: 50 min instead of 60, 12 km instead of 15 km")
        #expect(reason(.us) == "Shorter long run: 50 min instead of 60, 7.5 mi instead of 9.3 mi")
    }
}

// MARK: - Mixed day

extension SessionAdjusterTests {
    /// A mixed day: its exercises are only a fallback for older app versions, so they carry the plain-strength adjustments' targets.
    fileprivate func mixedDay() -> RoutineDay {
        var day = strengthDay([(sets: 4, group: nil), (sets: 3, group: nil)], rpe: 9)
        day.mixedCircuit = MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000)),
                                              MixedStep(exerciseID: "sled-push", target: .meters(50))])
        return day
    }

    @Test func mixedDayIsNotFineTuned() {
        let day = mixedDay()
        for category in [RecoveryCategory.optimal, .normal, .moderateFatigue] {
            #expect(SessionAdjuster.adjust(day, category: category) == AdjustedSession(day: day), "\(category)")
        }
    }

    @Test func mixedDayGetsTheRedDayAdvice() {
        let day = mixedDay()
        let adjusted = SessionAdjuster.adjust(day, category: .overreached)
        #expect(adjusted.day == day)
        #expect(adjusted.adjustments.map(\.kind) == [.replaceWithMobility])
    }
}
