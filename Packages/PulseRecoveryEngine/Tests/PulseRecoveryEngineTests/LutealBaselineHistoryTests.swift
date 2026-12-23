import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// The history the luteal baseline asks for (#278): the luteal phases of the last two cycles. With 60 nights, the oldest
/// one leaves the history during the phase (from day 21 for 28-day cycles, entirely on day 33) and the reference changes for
/// no physiological reason; the calculation must then be given the older nights of these two phases.
@Suite struct LutealBaselineHistoryTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    /// The late day of the phase; the early day is in the same cycle, a few days before.
    let lateDay = TestCalendar.day(2026, 12, 8)

    struct Unexpected: Error {}

    /// Four 5-day periods every `length` days, the last started on day 1 of the cycle of `lateDay`, which is on day
    /// `lateCycleDay`: three complete cycles before the current cycle.
    func flowDays(length: Int, lateCycleDay: Int) -> [Date] {
        (0..<4).flatMap { cycle in
            (0..<5).map { TestCalendar.shift(lateDay, by: -(lateCycleDay - 1 + cycle * length) + $0) }
        }
    }

    func context(_ flow: [Date], on day: Date) throws -> CycleContext {
        let estimate = try #require(CycleEstimator.estimate(flowDays: flow, on: day, calendar: TestCalendar.paris))
        let context = try #require(estimate.context)
        try #require(context.phase == .luteal)
        try #require(context.previousLutealPhases.count == 3)
        return context
    }

    /// `count` nights before `day`: in the luteal phase of the oldest cycle, SDNN 30 ms and heart rate 62; in those of the last
    /// two, 45 ms and 56; elsewhere, 60 ms and 50.
    func history(_ count: Int, before day: Date, cycle: CycleContext) -> [NightSample] {
        (1...count).map { age in
            let night = TestCalendar.shift(day, by: -age)
            let phase = cycle.previousLutealPhases.firstIndex { $0.contains(night) }
            let (sdnn, bpm): (Double, Double) = switch phase {
            case 0: (30, 62)
            case .some: (45, 56)
            case nil: (60, 50)
            }
            return NightSample(day: night, sdnnMs: sdnn, sdnnSampleCount: 4, restingHeartRate: bpm,
                               restingHeartRateSource: .appleNearWake, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        }
    }

    func result(on day: Date, nights: Int, cycle: CycleContext) throws -> RecoveryResult {
        let today = NightSample(day: day, sdnnMs: 46, sdnnSampleCount: 4, restingHeartRate: 56,
                                restingHeartRateSource: .appleNearWake, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let outcome = calculator.compute(day: day, today: today, history: history(nights, before: day, cycle: cycle), cycle: cycle)
        guard case .measured(let result) = outcome else { throw Unexpected() }
        return result
    }

    func restingBaseline(_ result: RecoveryResult) -> Double? {
        result.factors.first { $0.factor == .restingHeartRate }?.baselineValue
    }

    /// 28-day cycles, 60 nights (the default of #278): on day 17, the last two luteal phases are whole; on day 30, only 3
    /// nights of the second-to-last remain, and the reference has already changed; on day 34, it has none left and the
    /// calculation falls back on the last 14 days.
    @Test func sixtyNightsLoseTheOlderLutealPhaseDuringThePhase() throws {
        let flow = flowDays(length: 28, lateCycleDay: 34)
        let atDay17 = TestCalendar.shift(lateDay, by: -17)
        let atDay30 = TestCalendar.shift(lateDay, by: -4)
        let day17 = try result(on: atDay17, nights: 60, cycle: context(flow, on: atDay17))
        let day30 = try result(on: atDay30, nights: 60, cycle: context(flow, on: atDay30))
        let day34 = try result(on: lateDay, nights: 60, cycle: context(flow, on: lateDay))
        #expect(day17.insight?.hrvBaselineNights == 26)
        #expect(day30.insight?.hrvBaselineNights == 16)
        #expect(day34.insight?.cycle?.hrvComparedToCycles == false)
        #expect(day34.insight?.cycle?.restingHeartRateComparedToCycles == false)
    }

    /// 28-day cycles, 100 nights: the same reference on days 17, 30 and 34, made of the last two cycles.
    @Test func aHundredNightsKeepTheSameBaselineThroughThePhase() throws {
        let flow = flowDays(length: 28, lateCycleDay: 34)
        for day in [TestCalendar.shift(lateDay, by: -17), TestCalendar.shift(lateDay, by: -4), lateDay] {
            let result = try result(on: day, nights: 100, cycle: context(flow, on: day))
            #expect(result.insight?.cycle == CycleInsight(phase: .luteal, hrvComparedToCycles: true,
                                                          restingHeartRateComparedToCycles: true))
            #expect(result.insight?.hrvBaselineNights == 26, "Les deux dernières phases lutéales, 13 nuits chacune")
            #expect(restingBaseline(result) == 56)
        }
    }

    /// 32-day cycles: on day 34, the oldest phase has already left the 60 nights; 100 nights keep it.
    @Test func thirtyTwoDayCyclesNeedMoreThanSixtyNights() throws {
        let flow = flowDays(length: 32, lateCycleDay: 34)
        let early = TestCalendar.shift(lateDay, by: -12)
        let lateWithSixty = try result(on: lateDay, nights: 60, cycle: context(flow, on: lateDay))
        #expect(lateWithSixty.insight?.cycle?.hrvComparedToCycles == false)
        for day in [early, lateDay] {
            let result = try result(on: day, nights: 100, cycle: context(flow, on: day))
            #expect(result.insight?.cycle?.hrvComparedToCycles == true)
            #expect(result.insight?.cycle?.restingHeartRateComparedToCycles == true)
            #expect(restingBaseline(result) == 56)
        }
    }

    /// A longer history does not bring in a third cycle: the reference stays that of the last two.
    @Test func olderCyclesStayOutOfTheBaseline() throws {
        let flow = flowDays(length: 28, lateCycleDay: 34)
        let result = try result(on: lateDay, nights: 120, cycle: context(flow, on: lateDay))
        #expect(result.insight?.hrvBaselineNights == 26)
        #expect(restingBaseline(result) == 56)
        #expect(try RecoveryCalculator.lutealBaselinePhases(of: context(flow, on: lateDay), calendar: TestCalendar.paris).count == 2)
    }

    /// Unlogged periods about three months ago: a 56-day « cycle », left out of the mean. The luteal phase from before the gap
    /// is not that of the second-to-last cycle: it never makes the baseline. Without this rule, with the 110 days read, it was
    /// part of it on day 16 (11 nights) and not at all on day 27, and the score jumped in the middle of the phase.
    @Test func aForgottenPeriodKeepsTheSameBaselineThroughThePhase() throws {
        // The current cycle started 34 days before `lateDay`; the periods from 56 days ago were not logged.
        let currentStart = TestCalendar.shift(lateDay, by: -34)
        let flow = [0, 28, 84, 112].flatMap { ago in (0..<5).map { TestCalendar.shift(currentStart, by: -ago + $0) } }
        for cycleDay in 16...35 {
            let day = TestCalendar.shift(currentStart, by: cycleDay - 1)
            let estimate = try #require(CycleEstimator.estimate(flowDays: flow, on: day, calendar: TestCalendar.paris))
            let cycle = try #require(estimate.context)
            #expect(cycle.phase == .luteal, "Jour \(cycleDay)")
            #expect(cycle.previousLutealPhases.count == 2)
            #expect(RecoveryCalculator.lutealBaselinePhases(of: cycle, calendar: TestCalendar.paris).count == 1, "Jour \(cycleDay)")
            let result = try result(on: day, nights: 110, cycle: cycle)
            #expect(result.insight?.cycle?.hrvComparedToCycles == false, "Jour \(cycleDay)")
            #expect(result.insight?.cycle?.restingHeartRateComparedToCycles == false, "Jour \(cycleDay)")
        }
    }
}
