import Foundation
import PulseDomain
import PulseRecoveryEngine
import Testing

struct LoadDropRuleTests {
    private let bar = WeightRounding.plates(barKg: 20, smallestPlateKg: 1.25)

    private func routine(sets: Int = 3, range: ClosedRange<Int> = 8...12) -> RoutineExercise {
        RoutineExercise(order: 0, exercise: .content(id: "exercise"), sets: sets, repsMin: range.lowerBound,
                        repsMax: range.upperBound, targetRPE: 8, restSeconds: 90)
    }

    /// A completed set; `planned`: the reps proposed that day, the bottom of the 8–12 range by default.
    private func done(_ weight: Double?, _ reps: Int?, type: SetType = .working, seconds: Int? = nil,
                      planned: Int? = 8) -> WorkoutSet {
        WorkoutSet(order: 0, exercise: .content(id: "exercise"), exerciseName: "Exercice", setType: type, plannedReps: planned,
                   actualWeightKg: weight, actualReps: reps, durationSeconds: seconds)
    }

    private func drop(days: Int?, recent: [[WorkoutSet]] = [], range: ClosedRange<Int> = 8...12,
                      plateau: Bool = false) -> LoadDrop? {
        LoadDropRule.drop(daysSinceLast: days, recentSets: recent, exercise: routine(range: range), tracksDuration: false,
                          plateau: plateau)
    }

    // MARK: - Comeback after a pain (#245)

    @Test func anExerciseBackAfterAPainDropsTenPercent() {
        let painReturn = LoadDropRule.drop(daysSinceLast: 10, recentSets: [], exercise: routine(), tracksDuration: false,
                                           painReturn: true)
        #expect(painReturn == LoadDrop(reason: .painReturn, percent: 10))
        #expect(painReturn?.text == "Reprise après ta douleur : −10 %")
        // A break of more than four weeks keeps its own drop; the comeback after pain comes before the plateau.
        #expect(LoadDropRule.drop(daysSinceLast: 60, recentSets: [], exercise: routine(), tracksDuration: false,
                                  painReturn: true)?.reason == .layoff(weeks: 8))
        #expect(LoadDropRule.drop(daysSinceLast: 10, recentSets: [], exercise: routine(), tracksDuration: false, plateau: true,
                                  painReturn: true)?.reason == .painReturn)
        #expect(drop(days: 10) == nil)
    }

    @Test func anExerciseBackAfterAnIllnessBreakDropsTenPercent() {
        let illness = LoadDropRule.drop(daysSinceLast: 12, recentSets: [], exercise: routine(), tracksDuration: false,
                                        illnessReturn: true)
        #expect(illness == LoadDrop(reason: .illnessReturn, percent: 10))
        #expect(illness?.text == "Reprise après ta pause maladie : −10 %")
        // A layoff of more than four weeks keeps its own drop; the illness comeback comes before a pain return and a plateau.
        #expect(LoadDropRule.drop(daysSinceLast: 60, recentSets: [], exercise: routine(), tracksDuration: false,
                                  illnessReturn: true)?.reason == .layoff(weeks: 8))
        #expect(LoadDropRule.drop(daysSinceLast: 12, recentSets: [], exercise: routine(), tracksDuration: false, plateau: true,
                                  painReturn: true, illnessReturn: true)?.reason == .illnessReturn)
    }

    // MARK: - Comeback

    @Test func theLayoffCurveStepsUpWithTheWeeksOff() {
        // Overload (§7.10, Bosquet 2013): nothing up to four weeks, then −5% (4–8), −10% (8–12), −15% (12–16), −20%.
        let days = [0, 14, 28, 29, 56, 57, 84, 85, 112, 113, 300]
        #expect(days.map(LoadDropRule.layoffPercent(daysSinceLast:)) == [nil, nil, nil, 5, 5, 10, 10, 15, 15, 20, 20])
    }

    @Test func thePauseIsCountedInCalendarDays() throws {
        var paris = Calendar(identifier: .gregorian)
        paris.timeZone = try #require(TimeZone(identifier: "Europe/Paris"))
        // Monday 19:00, then two Mondays later at 18:30: 14 calendar days, even though half an hour is missing.
        let monday = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 19)))
        let twoMondaysLater = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 18, minute: 30)))
        #expect(LoadDropRule.calendarDays(from: monday, to: twoMondaysLater, calendar: paris) == 14)
        // Sunday 23:00 then Monday 01:00: one day.
        let sunday = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 23)))
        let mondayNight = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 1)))
        #expect(LoadDropRule.calendarDays(from: sunday, to: mondayNight, calendar: paris) == 1)
    }

    @Test func aLayoffNamesTheWeeksAndThePercent() throws {
        let layoff = try #require(drop(days: 44))
        #expect(layoff.reason == .layoff(weeks: 6) && layoff.percent == 5)
        #expect(abs(layoff.factor - 0.95) < 1e-9)
        #expect(layoff.text == "Reprise après 6 semaines : −5 %")
        #expect(drop(days: 28) == nil && drop(days: nil) == nil)
    }

    @Test func aLayoffOfJustOverFourWeeksSaysSo() {
        // 29 to 34 days: four full weeks, but beyond the four-week rule. « Reprise après 4 semaines »
        // would suggest that a four-week break is enough.
        #expect(drop(days: 29)?.text == "Reprise après plus de 4 semaines : −5 %")
        #expect(drop(days: 34)?.text == "Reprise après plus de 4 semaines : −5 %")
        #expect(drop(days: 35)?.text == "Reprise après 5 semaines : −5 %")
    }

    @Test func aLayoffWinsOverOldMisses() {
        let missed = [[done(60, 6)], [done(60, 6)]]
        #expect(drop(days: 50, recent: missed)?.reason == .layoff(weeks: 7))
    }

    // MARK: - Plateau

    @Test func aPlateauDropsTenPercentAndSaysWhy() throws {
        let plateau = try #require(drop(days: 3, plateau: true))
        #expect(plateau.reason == .plateau && plateau.percent == 10)
        #expect(plateau.text == "Plateau : on repart un peu plus léger, −10 %")
    }

    @Test func aLayoffWinsOverAPlateauAndAPlateauOverMisses() {
        let missed = [[done(60, 6)], [done(60, 6)]]
        #expect(drop(days: 50, recent: missed, plateau: true)?.reason == .layoff(weeks: 7))
        #expect(drop(days: 3, recent: missed, plateau: true)?.reason == .plateau)
    }

    @Test func aPlateauLowersTheLoadsToTheBottomOfTheRange() throws {
        let plateau = try #require(drop(days: 3, plateau: true))
        let last = [done(100, 9), done(100, 8)]
        let proposed = [ProposedSet(weightKg: 100, reps: 10), ProposedSet(weightKg: 100, reps: 9)]
        let lowered = try #require(LoadDropRule.lowered(proposed, lastSets: last, exercise: routine(sets: 2), tracksDuration: false,
                                                        drop: plateau, incrementKg: 2.5, rounding: bar))
        #expect(lowered == [ProposedSet(weightKg: 90, reps: 8), ProposedSet(weightKg: 90, reps: 8)])
    }

    // MARK: - Repeated failures

    @Test func twoSessionsInARowUnderTheRangeDropFivePercent() throws {
        let recent = [[done(60, 7), done(60, 8), done(60, 8)], [done(60, 6), done(60, 8), done(60, 9)]]
        let misses = try #require(drop(days: 3, recent: recent))
        #expect(misses.reason == .misses && misses.percent == 5)
        #expect(misses.text == "Deux séances sous la fourchette : −5 %")
    }

    @Test func missingMostSetsTwiceDropsTenPercent() {
        let recent = [[done(60, 7), done(60, 6), done(60, 8)], [done(60, 6), done(60, 7), done(60, 9)]]
        #expect(drop(days: 3, recent: recent)?.percent == 10)
    }

    @Test func oneMissedSessionOrMissesThatAreNotInARowDropNothing() {
        #expect(drop(days: 3, recent: [[done(60, 7)], [done(60, 9)]]) == nil)
        #expect(drop(days: 3, recent: [[done(60, 9)], [done(60, 7)]]) == nil)
        #expect(drop(days: 3, recent: [[done(60, 7)]]) == nil)
    }

    @Test func dropSetsAndUnloggedSetsAreNotMisses() {
        let recent = [[done(60, 8), done(40, 5, type: .drop), done(60, nil)], [done(60, 9), done(40, 4, type: .drop)]]
        #expect(drop(days: 3, recent: recent) == nil)
    }

    @Test func aPerSetRangeIsReadSetBySet() {
        var ramping = routine(range: 4...12)
        ramping.setTargets = [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 4, repsMax: 6)]
        let recent = [[done(60, 10, planned: 10), done(70, 4, planned: 4)], [done(60, 11, planned: 10), done(70, 5, planned: 4)]]
        #expect(LoadDropRule.drop(daysSinceLast: 3, recentSets: recent, exercise: ramping, tracksDuration: false) == nil)
        let missed = [[done(60, 9, planned: 10), done(70, 4, planned: 4)], [done(60, 9, planned: 10), done(70, 5, planned: 4)]]
        #expect(LoadDropRule.drop(daysSinceLast: 3, recentSets: missed, exercise: ramping, tracksDuration: false)?.percent == 5)
    }

    @Test func pastSetsAreJudgedAgainstTheirOwnTarget() {
        // A squat done as 5 × 5, added to a session with the default range (8–12) or moved to an 8–12 program:
        // 5 reps out of 5 planned are not failures.
        let fiveByFive = [[done(100, 5, planned: 5), done(100, 5, planned: 5)], [done(100, 5, planned: 5), done(100, 5, planned: 5)]]
        #expect(drop(days: 3, recent: fiveByFive) == nil)
        // Below the 5 planned, twice: a failure, even read with the 8–12 range.
        let missedFives = [[done(100, 4, planned: 5), done(100, 5, planned: 5)], [done(100, 4, planned: 5), done(100, 5, planned: 5)]]
        #expect(drop(days: 3, recent: missedFives)?.percent == 5)
        // A proposal above the bottom of the range (9 planned, 8 done) stays within the range.
        #expect(drop(days: 3, recent: [[done(60, 8, planned: 9)], [done(60, 8, planned: 9)]]) == nil)
    }

    @Test func withoutAPastTargetTheMissRuleStaysQuiet() {
        // A set without a saved proposal (imported, entered without a proposal) does not say what the target was.
        #expect(drop(days: 3, recent: [[done(60, 5, planned: nil)], [done(60, 5, planned: nil)]]) == nil)
        // A held exercise does not record its planned duration.
        let held = [[done(10, nil, seconds: 25, planned: nil)], [done(10, nil, seconds: 20, planned: nil)]]
        #expect(LoadDropRule.drop(daysSinceLast: 3, recentSets: held, exercise: routine(range: 30...60), tracksDuration: true) == nil)
    }

    // MARK: - Lowered loads

    @Test func aLoweredLoadIsRoundedAndAlwaysAtLeastOneStepDown() {
        #expect(LoadDropRule.lower(100, factor: 0.85, incrementKg: 2.5, rounding: bar) == 85)
        #expect(LoadDropRule.lower(60, factor: 0.95, incrementKg: 2.5, rounding: bar) == 57.5)
        // 19 kg does not exist: the dumbbell goes down one step.
        #expect(LoadDropRule.lower(20, factor: 0.95, incrementKg: 2, rounding: .increment) == 18)
        // The bar alone does not go down.
        #expect(LoadDropRule.lower(20, factor: 0.8, incrementKg: 2.5, rounding: bar) == 20)
    }

    @Test func aSmallLoadNeverDropsToZeroNorByFarMoreThanTheRule() {
        // A 2 kg dumbbell at a 2 kg step, a 5 kg machine at a 5 kg step: never 0 kg.
        #expect(LoadDropRule.lower(2, factor: 0.8, incrementKg: 2, rounding: .increment) == 2)
        #expect(LoadDropRule.lower(5, factor: 0.85, incrementKg: 5, rounding: .increment) == 5)
        // 4 kg → 2 kg would be −50% for a −5% rule: the load stays.
        #expect(LoadDropRule.lower(4, factor: 0.95, incrementKg: 2, rounding: .increment) == 4)
        // A step of at most twice the wanted drop passes: 10 kg −20% at a 2.5 step → 7.5 kg.
        #expect(LoadDropRule.lower(10, factor: 0.8, incrementKg: 2.5, rounding: .increment) == 7.5)
        // 2.5 kg under a 2.5 kg step after a six-week break: never under the smallest load.
        #expect(LoadDropRule.lower(2.5, factor: 0.8, incrementKg: 2.5, rounding: .increment) == 2.5)
    }

    @Test func aSmallLoadThatCannotDropGivesNoLoweredSets() throws {
        let layoff = try #require(drop(days: 30))
        #expect(LoadDropRule.lowered([ProposedSet(weightKg: 4, reps: 10)], lastSets: [done(4, 10)], exercise: routine(sets: 1),
                                     tracksDuration: false, drop: layoff, incrementKg: 2, rounding: .increment) == nil)
    }

    @Test func theLoweredSetsStartFromLastTimeAtTheBottomOfTheRange() throws {
        let layoff = try #require(drop(days: 130))
        let last = [done(100, 12), done(100, 10)]
        let proposed = [ProposedSet(weightKg: 102.5, reps: 8, isIncrease: true), ProposedSet(weightKg: 100, reps: 11)]
        let lowered = try #require(LoadDropRule.lowered(proposed, lastSets: last, exercise: routine(sets: 2), tracksDuration: false,
                                                        drop: layoff, incrementKg: 2.5, rounding: bar))
        #expect(lowered == [ProposedSet(weightKg: 80, reps: 8), ProposedSet(weightKg: 80, reps: 8)])
    }

    @Test func nothingToLowerGivesNoLoweredSets() throws {
        let layoff = try #require(drop(days: 45))
        let unloaded = [ProposedSet(weightKg: nil, reps: 9)]
        #expect(LoadDropRule.lowered(unloaded, lastSets: [done(nil, 8)], exercise: routine(sets: 1), tracksDuration: false,
                                     drop: layoff, incrementKg: 2.5, rounding: bar) == nil)
        let atTheBar = [ProposedSet(weightKg: 20, reps: 9)]
        #expect(LoadDropRule.lowered(atTheBar, lastSets: [done(20, 8)], exercise: routine(sets: 1), tracksDuration: false,
                                     drop: layoff, incrementKg: 2.5, rounding: bar) == nil)
    }
}
