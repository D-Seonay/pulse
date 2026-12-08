import Foundation
@testable import PulseRecoveryEngine
import Testing

/// La phase du cycle estimée à partir des jours de règles notés (#243).
@Suite struct CycleEstimatorTests {
    let calendar = TestCalendar.paris
    let day = TestCalendar.day(2026, 12, 8)

    /// Des règles de `length` jours qui commencent `ago` jours avant `day`.
    func period(startingDaysAgo ago: Int, length: Int = 5) -> [Date] {
        (0..<length).map { TestCalendar.shift(day, by: -ago + $0) }
    }

    func estimate(_ flowDays: [Date], on date: Date? = nil) -> CycleEstimate? {
        CycleEstimator.estimate(flowDays: flowDays, on: date ?? day, calendar: calendar)
    }

    @Test func noFlowDayGivesNoEstimate() {
        #expect(estimate([]) == nil)
    }

    @Test func flowDaysAfterTheDayAreIgnored() {
        #expect(estimate(period(startingDaysAgo: -3)) == nil)
    }

    @Test func singlePeriodUsesTheDefaultLength() throws {
        let result = try #require(estimate(period(startingDaysAgo: 9)))
        #expect(result.averageLength == 28)
        #expect(result.completeCycles == 0)
        #expect(result.cycleDay == 10)
        #expect(result.phase == .follicular)
        #expect(result.previousLutealPhases.isEmpty)
    }

    /// Un seul cycle complet, de 32 jours : la moyenne attend deux cycles, 28 reste.
    @Test func oneCompleteCycleKeepsTheDefaultLength() throws {
        let result = try #require(estimate(period(startingDaysAgo: 42) + period(startingDaysAgo: 10)))
        #expect(result.completeCycles == 1)
        #expect(result.averageLength == 28)
        #expect(result.previousLutealPhases.count == 1)
    }

    @Test func averageOfTheLastCompleteCycles() throws {
        // Cycles de 30 et 32 jours : moyenne 31.
        let flow = period(startingDaysAgo: 72) + period(startingDaysAgo: 42) + period(startingDaysAgo: 10)
        let result = try #require(estimate(flow))
        #expect(result.completeCycles == 2)
        #expect(result.averageLength == 31)
        #expect(result.periodStarts == [TestCalendar.shift(day, by: -72), TestCalendar.shift(day, by: -42),
                                        TestCalendar.shift(day, by: -10)])
    }

    @Test func averageIsClampedToAPlausibleRange() {
        #expect(CycleEstimator.averageLength([44, 44]) == 40)
        #expect(CycleEstimator.averageLength([19, 18]) == 21)
        #expect(CycleEstimator.averageLength([30]) == 28)
        #expect(CycleEstimator.averageLength([20, 30, 30, 30, 30, 30, 30]) == 30, "Seuls les six derniers comptent")
    }

    /// Un intervalle de 60 jours veut dire des règles non notées : il ne compte ni dans la moyenne ni dans les phases lutéales.
    @Test func implausiblyLongCyclesAreLeftOut() throws {
        let flow = period(startingDaysAgo: 150) + period(startingDaysAgo: 90) + period(startingDaysAgo: 62)
            + period(startingDaysAgo: 34) + period(startingDaysAgo: 6)
        let result = try #require(estimate(flow))
        #expect(result.completeCycles == 3)
        #expect(result.averageLength == 28)
        #expect(result.previousLutealPhases.count == 3)
    }

    @Test func phasesAcrossA28DayCycle() {
        let phases = (1...36).map { CycleEstimator.phase(cycleDay: $0, periodDays: 5, length: 28) }
        #expect(phases[0..<5].allSatisfy { $0 == .menstrual })
        #expect(phases[5..<12].allSatisfy { $0 == .follicular }, "Jours 6 à 12")
        #expect(phases[12..<15].allSatisfy { $0 == .ovulation }, "Jours 13 à 15 : 28 − 14, plus ou moins 1 jour")
        #expect(phases[15..<35].allSatisfy { $0 == .luteal }, "Jours 16 à 35 : jusqu'à 7 jours de retard")
        #expect(phases[35] == nil, "Au-delà, les règles suivantes n'ont sans doute pas été notées")
    }

    @Test func ovulationFollowsTheAverageLength() {
        #expect(CycleEstimator.phase(cycleDay: 18, periodDays: 5, length: 32) == .ovulation)
        #expect(CycleEstimator.phase(cycleDay: 16, periodDays: 5, length: 32) == .follicular)
        #expect(CycleEstimator.phase(cycleDay: 20, periodDays: 5, length: 32) == .luteal)
    }

    @Test func todayInTheLutealPhase() throws {
        let result = try #require(estimate(period(startingDaysAgo: 20)))
        #expect(result.cycleDay == 21)
        #expect(result.phase == .luteal)
        #expect(result.context?.phase == .luteal)
    }

    @Test func noPhaseWithoutRecentData() throws {
        let result = try #require(estimate(period(startingDaysAgo: 61)))
        #expect(result.phase == nil)
        #expect(result.context == nil)
    }

    /// Un saignement isolé dix jours après le début des règles n'ouvre pas un nouveau cycle.
    @Test func spottingDoesNotStartACycle() throws {
        let flow = period(startingDaysAgo: 20) + [TestCalendar.shift(day, by: -10)]
        let result = try #require(estimate(flow))
        #expect(result.periodStarts == [TestCalendar.shift(day, by: -20)])
        #expect(result.lastPeriodEnd == TestCalendar.shift(day, by: -16))
    }

    /// Un jour sans règles noté au milieu des règles ne les coupe pas en deux.
    @Test func aGapOfAFewDaysStaysInTheSamePeriod() throws {
        let flow = [TestCalendar.shift(day, by: -5), TestCalendar.shift(day, by: -3), TestCalendar.shift(day, by: -2)]
        let result = try #require(estimate(flow))
        #expect(result.periodStarts == [TestCalendar.shift(day, by: -5)])
        #expect(result.lastPeriodEnd == TestCalendar.shift(day, by: -2))
        #expect(result.phase == .follicular, "Jour 6, après le dernier jour de règles noté")
    }

    /// Phase lutéale d'un cycle de 30 jours : du jour 18 (lendemain de l'ovulation, 16 ± 1) au jour 30.
    @Test func lutealPhaseOfACompleteCycle() throws {
        let start = TestCalendar.day(2026, 10, 1)
        let luteal = try #require(CycleEstimator.lutealPhase(start: start, length: 30, calendar: calendar))
        #expect(luteal.lowerBound == TestCalendar.day(2026, 10, 18))
        #expect(luteal.upperBound == TestCalendar.day(2026, 10, 30))
    }

    @Test func severalSamplesOnTheSameDayCountOnce() throws {
        let morning = TestCalendar.date(2026, 12, 1, 8, 0)
        let evening = TestCalendar.date(2026, 12, 1, 21, 0)
        let result = try #require(estimate([morning, evening]))
        #expect(result.periodStarts == [TestCalendar.day(2026, 12, 1)])
        #expect(result.cycleDay == 8)
    }
}
