import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

@Suite struct RecoveryCalculatorTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 20)

    /// 14 nights, sdnn alternating 49 / 51, resting heart rate 50, 450 min including 90 deep.
    var fourteenNights: [NightSample] {
        (1...14).map { i in
            NightSample(day: TestCalendar.shift(day, by: -i),
                        sdnnMs: i.isMultiple(of: 2) ? 49 : 51, restingHeartRate: 50,
                        sleep: .init(asleepMinutes: 450, deepMinutes: 90))
        }
    }

    func measured(_ outcome: RecoveryOutcome) throws -> RecoveryResult {
        guard case .measured(let result) = outcome else {
            Issue.record("expected measured, got \(outcome)")
            throw TestFailure()
        }
        return result
    }

    struct TestFailure: Error {}

    @Test func fourteenNightsReady() throws {
        let today = NightSample(day: day, sdnnMs: 60, restingHeartRate: 49, sleep: .init(asleepMinutes: 480, deepMinutes: 100))
        let r = try measured(calculator.compute(day: day, today: today, history: fourteenNights))
        // Sleep: 100 last night, but 30 min less on each of the 6 nights before → 1 h 30 of debt (score 81.25).
        // 98.59 before the engine rounding.
        #expect(r.score == 99)
        #expect(r.category == .optimal)
        #expect(r.calibration == .ready)
        #expect(r.missing.isEmpty)
        #expect(r.allowsProgressiveOverload)
        #expect(r.factors.map(\.weight) == [0.5, 0.25, 0.25])
        #expect(r.factors.map(\.factor) == [.hrv, .restingHeartRate, .sleep])
    }

    @Test func missingHRVRenormalizesWeights() throws {
        let today = NightSample(day: day, sdnnMs: nil, restingHeartRate: 52, sleep: .init(asleepMinutes: 420, deepMinutes: 84))
        let r = try measured(calculator.compute(day: day, today: today, history: fourteenNights))
        #expect(r.score == 84) // 83,75 : sommeil 91,25 la nuit dernière, 2 h 30 de dette
        #expect(r.category == .normal)
        #expect(r.missing == [.hrv])
        #expect(r.calibration == .ready)
        #expect(r.factors.map(\.weight) == [0.5, 0.5])
        #expect(r.factors.map(\.factor) == [.restingHeartRate, .sleep])
        #expect(r.allowsProgressiveOverload == false)
    }

    /// 14 nights including 3 with an outlier SDNN (0, 400, -5): only 11 count in the calibration.
    @Test func calibrationCountsOnlyValidSDNNNights() throws {
        var history = fourteenNights
        history[0].sdnnMs = 0
        history[5].sdnnMs = 400
        history[9].sdnnMs = -5
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let r = try measured(calculator.compute(day: day, today: today, history: history))
        #expect(r.calibration == .calibrating(nights: 11))
        #expect(r.missing.isEmpty)
    }

    @Test func eightNightsIsCalibrating() throws {
        let history = (1...8).map {
            NightSample(day: TestCalendar.shift(day, by: -$0), sdnnMs: 50, restingHeartRate: 50,
                        sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        }
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let r = try measured(calculator.compute(day: day, today: today, history: history))
        #expect(abs(r.score - 95) < 1e-6)
        #expect(r.calibration == .calibrating(nights: 8))
        #expect(r.missing.isEmpty)
        #expect(r.allowsProgressiveOverload == false)
    }

    @Test func threeNightsDropsHRVButKeepsOthers() throws {
        let history = (1...3).map {
            NightSample(day: TestCalendar.shift(day, by: -$0), sdnnMs: 50, restingHeartRate: 50,
                        sleep: .init(asleepMinutes: 450, deepMinutes: 90))
        }
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 450, deepMinutes: 90))
        let r = try measured(calculator.compute(day: day, today: today, history: history))
        #expect(r.missing == [.hrv])
        #expect(r.calibration == .calibrating(nights: 3))
        #expect(r.score == 96) // 95,53 // 1 h 34 de dette sur les 4 nuits connues
    }

    @Test func twoMissingFactorsNeedsCheckIn() {
        let today = NightSample(day: day, sdnnMs: nil, restingHeartRate: nil, sleep: nil)
        let outcome = calculator.compute(day: day, today: today, history: [])
        #expect(outcome == .needsCheckIn(missing: [.hrv, .restingHeartRate, .sleep]))
    }

    @Test func sleepAloneGivesMeasuredScore() throws {
        let history = (1...6).map {
            NightSample(day: TestCalendar.shift(day, by: -$0), sdnnMs: nil, restingHeartRate: nil,
                        sleep: .init(asleepMinutes: 480, deepMinutes: 90))
        }
        let today = NightSample(day: day, sdnnMs: nil, restingHeartRate: nil, sleep: .init(asleepMinutes: 480, deepMinutes: 90))
        let r = try measured(calculator.compute(day: day, today: today, history: history))
        #expect(r.factors.map(\.factor) == [.sleep])
        #expect(r.factors.first?.weight == 1)
        #expect(r.missing == [.hrv, .restingHeartRate])
        #expect(r.score == RecoveryScore.rounded(r.factors[0].score))
    }

    @Test func incompleteNightAloneNeedsCheckIn() {
        let today = NightSample(day: day, sdnnMs: nil, restingHeartRate: nil, sleep: .init(asleepMinutes: 120, deepMinutes: nil))
        let outcome = calculator.compute(day: day, today: today, history: [])
        #expect(outcome == .needsCheckIn(missing: [.hrv, .restingHeartRate, .sleep]))
    }

    @Test func heartSignalAloneNeedsCheckIn() {
        let history = (1...3).map {
            NightSample(day: TestCalendar.shift(day, by: -$0), sdnnMs: nil, restingHeartRate: 50, sleep: nil)
        }
        let today = NightSample(day: day, sdnnMs: nil, restingHeartRate: 52, sleep: nil)
        let outcome = calculator.compute(day: day, today: today, history: history)
        #expect(outcome == .needsCheckIn(missing: [.hrv, .sleep]))
    }

    @Test(arguments: [([Factor](), false), ([.sleep], true), ([.hrv], false), ([.restingHeartRate], false),
                      ([.hrv, .restingHeartRate], true), ([.restingHeartRate, .sleep], true)])
    func enoughForScore(present: [Factor], expected: Bool) {
        #expect(RecoveryCalculator.isEnoughForScore(present) == expected)
    }

    /// 42 nights, one in `stride` has an SDNN. The calibration counts the valid nights of the previous 28 days (14 then 9),
    /// the baseline those of the previous 14 days (7, then 4: no baseline).
    @Test(arguments: [(2, CalibrationState.ready, [Factor]()), (3, CalibrationState.calibrating(nights: 9), [Factor.hrv])])
    func gapsInHistoryUseCalendarWindow(stride: Int, expected: CalibrationState, expectedMissing: [Factor]) throws {
        let history = (1...42).map { offset in
            NightSample(day: TestCalendar.shift(day, by: -offset),
                        sdnnMs: offset.isMultiple(of: stride) ? 50 : nil, restingHeartRate: 50, sleep: nil)
        }
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let r = try measured(calculator.compute(day: day, today: today, history: history))
        #expect(r.calibration == expected)
        #expect(r.missing == expectedMissing)
    }

    /// 28 nights, sdnn alternating 49 / 51, where those in `missing` (in days before the day) have no SDNN.
    func twentyEightNights(without missing: Set<Int> = []) -> [NightSample] {
        (1...28).map { i in
            NightSample(day: TestCalendar.shift(day, by: -i),
                        sdnnMs: missing.contains(i) ? nil : (i.isMultiple(of: 2) ? 49 : 51), restingHeartRate: 50,
                        sleep: .init(asleepMinutes: 450, deepMinutes: 90))
        }
    }

    /// The watch charging one night in the fortnight: the calibration, counted over 28 days, does not restart from 13 nights.
    @Test func oneNightWithoutHRVKeepsTheCalibration() throws {
        let today = NightSample(day: day, sdnnMs: 60, restingHeartRate: 49, sleep: .init(asleepMinutes: 480, deepMinutes: 100))
        let r = try measured(calculator.compute(day: day, today: today, history: twentyEightNights(without: [4])))
        #expect(r.calibration == .ready)
        #expect(r.missing.isEmpty)
        #expect(r.allowsProgressiveOverload)
    }

    /// A new user always needs 14 nights: 13 valid nights in the 28 days is still calibrating.
    @Test func thirteenValidNightsInTwentyEightDaysIsCalibrating() throws {
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let thirteen = try measured(calculator.compute(day: day, today: today, history: twentyEightNights(without: Set(14...28))))
        #expect(thirteen.calibration == .calibrating(nights: 13))
        let spread = try measured(calculator.compute(day: day, today: today,
                                                     history: twentyEightNights(without: Set(stride(from: 1, through: 27, by: 2)))))
        #expect(spread.calibration == .ready, "14 valid nights, every other one")
        let older = (29...60).map {
            NightSample(day: TestCalendar.shift(day, by: -$0), sdnnMs: 50, restingHeartRate: 50, sleep: nil)
        }
        let beyond = try measured(calculator.compute(day: day, today: today,
                                                     history: twentyEightNights(without: Set(14...28)) + older))
        #expect(beyond.calibration == .calibrating(nights: 13), "The nights from before the 28 days do not count")
    }

    /// Only the calibration looks at 28 days: the mean and the standard deviation stay those of the previous 14 nights.
    @Test func theBaselineKeepsItsFourteenDayWindow() throws {
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let older = (15...28).map {
            NightSample(day: TestCalendar.shift(day, by: -$0), sdnnMs: 120, restingHeartRate: 50, sleep: nil)
        }
        let short = try measured(calculator.compute(day: day, today: today, history: fourteenNights))
        let long = try measured(calculator.compute(day: day, today: today, history: fourteenNights + older))
        #expect(long.factors == short.factors)
        #expect(long.score == short.score)
    }

    @Test func todaySDNNOutOfRangeIsMissing() throws {
        let today = NightSample(day: day, sdnnMs: 0, restingHeartRate: 49, sleep: .init(asleepMinutes: 480, deepMinutes: 100))
        let r = try measured(calculator.compute(day: day, today: today, history: fourteenNights))
        #expect(r.missing.contains(.hrv))
    }

    @Test func sleepGoalChangesTheSleepFactor() throws {
        let today = NightSample(day: day, sdnnMs: 50, restingHeartRate: 50, sleep: .init(asleepMinutes: 420, deepMinutes: nil))
        let byDefault = try measured(calculator.compute(day: day, today: today, history: fourteenNights))
        // 87.5 last night (7 h out of 8 h); 2 h 30 of debt (score 68.75) → 70% × 87.5 + 30% × 68.75.
        #expect(abs((byDefault.factors.first { $0.factor == .sleep }?.score ?? 0) - 81.875) < 1e-6)
        #expect(byDefault.insight?.sleepDebtMinutes == 150)
        let toGoal = try measured(calculator.compute(day: day, today: today, history: fourteenNights, sleepGoalMinutes: 420))
        #expect(toGoal.factors.first { $0.factor == .sleep }?.score == 100)
        #expect(toGoal.insight?.sleepDebtMinutes == 0)
    }
}
