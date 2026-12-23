import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// The luteal baseline (#243): in the luteal phase, the day's HRV and resting heart rate are compared with the luteal nights
/// of the previous cycles when there are enough, otherwise the usual calculation stays.
@Suite struct LutealBaselineTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 12, 8)

    /// The luteal phases of two 28-day cycles started 76 and 48 days before the day: days −61 to −49 and −33 to −21.
    var lutealPhases: [ClosedRange<Date>] {
        [TestCalendar.shift(day, by: -61)...TestCalendar.shift(day, by: -49),
         TestCalendar.shift(day, by: -33)...TestCalendar.shift(day, by: -21)]
    }

    func isLuteal(_ age: Int) -> Bool {
        (49...61).contains(age) || (21...33).contains(age)
    }

    /// 60 nights: SDNN 45 ms and resting heart rate 56 in the previous luteal phases, 60 ms and 50 elsewhere; 8 h of sleep.
    func history(luteal: (Int) -> Bool = { _ in true }) -> [NightSample] {
        (1...60).map { age in
            let inLuteal = isLuteal(age) && luteal(age)
            return NightSample(day: TestCalendar.shift(day, by: -age), sdnnMs: inLuteal ? 45 : 60, sdnnSampleCount: 4,
                               restingHeartRate: inLuteal ? 56 : 50, restingHeartRateSource: .appleNearWake,
                               sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        }
    }

    var today: NightSample {
        NightSample(day: day, sdnnMs: 46, sdnnSampleCount: 4, restingHeartRate: 56, restingHeartRateSource: .appleNearWake,
                    sleep: .init(asleepMinutes: 480, deepMinutes: 96))
    }

    func measured(_ outcome: RecoveryOutcome) throws -> RecoveryResult {
        guard case .measured(let result) = outcome else { throw Unexpected() }
        return result
    }

    func factor(_ factor: Factor, of result: RecoveryResult) -> FactorScore? {
        result.factors.first { $0.factor == factor }
    }

    struct Unexpected: Error {}

    @Test func lutealDayComparesToPreviousLutealNights() throws {
        let plain = try measured(calculator.compute(day: day, today: today, history: history()))
        let cycle = CycleContext(phase: .luteal, previousLutealPhases: lutealPhases)
        let luteal = try measured(calculator.compute(day: day, today: today, history: history(), cycle: cycle))

        #expect(factor(.hrv, of: plain)?.baselineValue.map { Int($0.rounded()) } == 60)
        #expect(factor(.hrv, of: luteal)?.baselineValue.map { Int($0.rounded()) } == 45)
        #expect(factor(.restingHeartRate, of: luteal)?.baselineValue == 56)
        #expect(factor(.restingHeartRate, of: luteal)?.score == 100)
        #expect(luteal.score > plain.score, "L'écart lutéal n'est plus lu comme de la fatigue")
        #expect(luteal.insight?.hrvBaselineNights == 25)
        #expect(luteal.insight?.cycle == CycleInsight(phase: .luteal, hrvComparedToCycles: true,
                                                      restingHeartRateComparedToCycles: true))
        #expect(luteal.calibration == plain.calibration, "Le cycle ne touche pas à la calibration")
    }

    @Test func otherPhasesKeepTheUsualBaseline() throws {
        let plain = try measured(calculator.compute(day: day, today: today, history: history()))
        for phase in [CyclePhase.menstrual, .follicular, .ovulation] {
            let cycle = CycleContext(phase: phase, previousLutealPhases: lutealPhases)
            let result = try measured(calculator.compute(day: day, today: today, history: history(), cycle: cycle))
            #expect(result.score == plain.score)
            #expect(result.insight?.cycle == CycleInsight(phase: phase, hrvComparedToCycles: false,
                                                          restingHeartRateComparedToCycles: false))
        }
    }

    /// A single previous cycle, even with 13 nights: the luteal baseline waits for two cycles.
    @Test func oneCycleIsNotEnough() throws {
        let plain = try measured(calculator.compute(day: day, today: today, history: history()))
        let cycle = CycleContext(phase: .luteal, previousLutealPhases: [lutealPhases[1]])
        let result = try measured(calculator.compute(day: day, today: today, history: history(), cycle: cycle))
        #expect(result.score == plain.score)
        #expect(result.insight?.cycle?.hrvComparedToCycles == false)
        #expect(result.insight?.cycle?.restingHeartRateComparedToCycles == false)
        #expect(result.insight?.hrvBaselineNights == plain.insight?.hrvBaselineNights)
    }

    /// Two cycles but 5 measured nights in all: fewer than 6, the usual calculation stays.
    @Test func fewerThanSixNightsIsNotEnough() throws {
        let sparse = history().map { night -> NightSample in
            let age = TestCalendar.paris.dateComponents([.day], from: night.day, to: day).day ?? 0
            guard isLuteal(age), ![21, 22, 23, 49, 50].contains(age) else { return night }
            return NightSample(day: night.day, sdnnMs: nil, restingHeartRate: nil, sleep: night.sleep)
        }
        let plain = try measured(calculator.compute(day: day, today: today, history: sparse))
        let cycle = CycleContext(phase: .luteal, previousLutealPhases: lutealPhases)
        let result = try measured(calculator.compute(day: day, today: today, history: sparse, cycle: cycle))
        #expect(result.score == plain.score)
        #expect(result.insight?.cycle?.hrvComparedToCycles == false)
    }

    @Test func noCycleLeavesTheInsightEmpty() throws {
        let result = try measured(calculator.compute(day: day, today: today, history: history()))
        #expect(result.insight?.cycle == nil)
    }

    /// The reading of the « Pourquoi » screen follows the same choice as the score.
    @Test func insightFollowsTheSameChoice() {
        let cycle = CycleContext(phase: .luteal, previousLutealPhases: lutealPhases)
        let insight = calculator.insight(day: day, today: today, history: history(), cycle: cycle)
        #expect(insight.hrvBaselineNights == 25)
        #expect(insight.cycle?.hrvComparedToCycles == true)
        #expect(insight.cycle?.restingHeartRateComparedToCycles == true)
    }

    /// Today's night read at the overnight lowest is compared by its Apple sample with the luteal nights, which no longer have
    /// an overnight lowest (kept 10 days).
    @Test func overnightLowestFallsBackToAppleSamplesOfLutealNights() throws {
        var night = today
        night.restingHeartRateSource = .overnightLowest
        night.restingHeartRate = 52
        night.appleRestingHeartRate = 56
        let cycle = CycleContext(phase: .luteal, previousLutealPhases: lutealPhases)
        let result = try measured(calculator.compute(day: day, today: night, history: history(), cycle: cycle))
        #expect(result.insight?.restingHeartRateSource == .appleNearWake)
        #expect(factor(.restingHeartRate, of: result)?.baselineValue == 56)
        #expect(result.insight?.cycle?.restingHeartRateComparedToCycles == true)
    }
}
