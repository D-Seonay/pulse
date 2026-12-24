import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

@Suite struct SleepDebtTests {
    func nights(_ minutes: [Int?]) -> [SleepDebt.Night] {
        minutes.enumerated().compactMap { age, asleep in asleep.map { SleepDebt.Night(age: age, asleepMinutes: $0) } }
    }

    @Test func lastNightCountsInFullAndOlderNightsFade() {
        #expect(SleepDebt.weight(age: 0) == 1)
        #expect(abs((0..<7).reduce(0.0) { $0 + SleepDebt.weight(age: $1) } - 4) < 1e-9)
        // 30 min less each night: 30 × 4.
        #expect(SleepDebt.minutes(nights: nights(Array(repeating: 450, count: 7)), goalMinutes: 480) == 120)
    }

    /// A single night that is one hour too short makes one hour of debt, no more.
    @Test func oneShortNightIsNeverMoreThanItsGap() {
        #expect(SleepDebt.minutes(nights: nights([420]), goalMinutes: 480) == 60)
    }

    @Test func recentNightsWeighMore() {
        let lastNightShort = SleepDebt.minutes(nights: nights([420, 480, 480, 480, 480, 480, 480]), goalMinutes: 480)
        let oldNightShort = SleepDebt.minutes(nights: nights([480, 480, 480, 480, 480, 480, 420]), goalMinutes: 480)
        #expect(lastNightShort == 60)
        #expect(oldNightShort == 9) // 60 / 7
    }

    /// Three nights of 5 h 30 then one night of 8 h: the debt stays, the last night erases nothing.
    @Test func aGoodNightDoesNotEraseThreeShortOnes() {
        let debt = SleepDebt.minutes(nights: nights([480, 330, 330, 330]), goalMinutes: 480)
        #expect(debt == 321) // 150 × (6 + 5 + 4) / 7
        #expect(SleepDebt.score(debtMinutes: debt, goalMinutes: 480) < 40)
    }

    @Test func aSurplusRepaysOnlyHalf() {
        // Last night 9 h (+60 → −30 by half); the night before 7 h (60 × 6/7 ≈ 51.4).
        #expect(SleepDebt.minutes(nights: nights([540, 420]), goalMinutes: 480) == 21)
    }

    @Test func theDebtIsNeverNegative() {
        #expect(SleepDebt.minutes(nights: nights([600, 600, 600]), goalMinutes: 480) == 0)
    }

    @Test func nightsWithoutDataCountForNothing() {
        #expect(SleepDebt.minutes(nights: nights([480, nil, nil, 420]), goalMinutes: 480) == 34) // 60 × 4/7
        #expect(SleepDebt.minutes(nights: [], goalMinutes: 480) == 0)
    }

    @Test func nightsOutsideTheWindowAreIgnored() {
        let outside = [SleepDebt.Night(age: 7, asleepMinutes: 0), SleepDebt.Night(age: -1, asleepMinutes: 0)]
        #expect(SleepDebt.minutes(nights: outside, goalMinutes: 480) == 0)
    }

    @Test func theScoreFallsToZeroAtOneFullNightOfDebt() {
        #expect(SleepDebt.score(debtMinutes: 0, goalMinutes: 480) == 100)
        #expect(SleepDebt.score(debtMinutes: 240, goalMinutes: 480) == 50)
        #expect(SleepDebt.score(debtMinutes: 900, goalMinutes: 480) == 0)
    }

    @Test func theSleepFactorIsSeventyPercentLastNightThirtyPercentDebt() {
        #expect(SleepDebt.sleepFactor(lastNightScore: 100, debtScore: 0) == 70)
        #expect(abs(SleepDebt.sleepFactor(lastNightScore: 80, debtScore: 50) - 71) < 1e-9)
    }
}

/// A partially recorded night (watch put back on at dawn) is not a short night (#197).
@Suite struct IncompleteNightTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 20)

    func history(asleep: Int = 450) -> [NightSample] {
        (1...14).map { offset in
            NightSample(day: TestCalendar.shift(day, by: -offset), sdnnMs: offset.isMultiple(of: 2) ? 49 : 51, restingHeartRate: 50,
                        sleep: .init(asleepMinutes: asleep, deepMinutes: 90))
        }
    }

    func today(asleep: Int?) -> NightSample {
        NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: asleep.map { .init(asleepMinutes: $0, deepMinutes: nil) })
    }

    @Test func anIncompleteNightCountsForNothingInTheDebt() {
        let nights = [SleepDebt.Night(age: 0, asleepMinutes: 480), SleepDebt.Night(age: 1, asleepMinutes: 20)]
        #expect(SleepDebt.minutes(nights: nights, goalMinutes: 480) == 0)
        // At the threshold, the night counts: exactly 3 h makes 5 h of debt.
        #expect(SleepDebt.minutes(nights: [SleepDebt.Night(age: 0, asleepMinutes: 180)], goalMinutes: 480) == 300)
        #expect(SleepDebt.minutes(nights: [SleepDebt.Night(age: 0, asleepMinutes: 179)], goalMinutes: 480) == 0)
    }

    /// 20 recorded minutes: the sleep factor is left out, as with no data, and the score is that of a night without sleep.
    @Test func twentyRecordedMinutesLeaveTheSleepFactorOut() throws {
        guard case .measured(let partial) = calculator.compute(day: day, today: today(asleep: 20), history: history()),
              case .measured(let none) = calculator.compute(day: day, today: today(asleep: nil), history: history()) else {
            Issue.record("measured score expected")
            return
        }
        #expect(partial.missing == [.sleep])
        #expect(partial.factors.map(\.factor) == [.hrv, .restingHeartRate])
        #expect(partial.score == none.score && partial.category == none.category)
        #expect(partial.insight?.sleepDebtMinutes == nil)
        #expect(!partial.allowsProgressiveOverload)
    }

    @Test func theThresholdIsThreeHours() throws {
        guard case .measured(let below) = calculator.compute(day: day, today: today(asleep: 179), history: history()),
              case .measured(let atThreshold) = calculator.compute(day: day, today: today(asleep: 180), history: history()) else {
            Issue.record("measured score expected")
            return
        }
        #expect(below.missing == [.sleep])
        #expect(atThreshold.missing.isEmpty)
    }

    /// An incomplete night from two days ago does not weigh six days in the debt: it counts as a night with no data.
    @Test func anIncompleteNightInTheWeekIsLeftOutOfTheDebt() {
        var partial = history(asleep: 480)
        partial[1].sleep = .init(asleepMinutes: 20, deepMinutes: nil)
        var missing = history(asleep: 480)
        missing[1].sleep = nil
        let withPartial = calculator.insight(day: day, today: today(asleep: 480), history: partial)
        let withMissing = calculator.insight(day: day, today: today(asleep: 480), history: missing)
        #expect(withPartial.sleepDebtMinutes == 0)
        #expect(withPartial.sleepDebtMinutes == withMissing.sleepDebtMinutes)
    }
}
