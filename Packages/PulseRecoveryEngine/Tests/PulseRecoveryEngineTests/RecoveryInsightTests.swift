import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Robust HRV baseline (#115), sleep debt (#117), nighttime resting heart rate (#118) and morning feeling (#119).
@Suite struct RecoveryInsightTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 20)

    /// 14 nights at 8 h of sleep (no debt), SDNN 48 to 52 ms measured 4 times, resting heart rate 50 the lowest of the night.
    func history(sdnn: (Int) -> Double = { 48 + Double($0 % 5) }, samples: (Int) -> Int? = { _ in 4 },
                 source: RestingHeartRateSource? = .overnightLowest, rhr: Double = 50, apple: Double? = nil) -> [NightSample] {
        (1...14).map { age in
            NightSample(day: TestCalendar.shift(day, by: -age), sdnnMs: sdnn(age), sdnnSampleCount: samples(age),
                        restingHeartRate: rhr, restingHeartRateSource: source, appleRestingHeartRate: apple,
                        sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        }
    }

    func today(sdnn: Double? = 50, rhr: Double? = 50, source: RestingHeartRateSource? = .overnightLowest,
               apple: Double? = nil, asleep: Int = 480) -> NightSample {
        NightSample(day: day, sdnnMs: sdnn, sdnnSampleCount: 4, restingHeartRate: rhr, restingHeartRateSource: source,
                    appleRestingHeartRate: apple, sleep: .init(asleepMinutes: asleep, deepMinutes: asleep / 5))
    }

    func restingHeartRate(_ result: RecoveryResult) -> FactorScore? {
        result.factors.first { $0.factor == .restingHeartRate }
    }

    func measured(_ outcome: RecoveryOutcome) throws -> RecoveryResult {
        guard case .measured(let result) = outcome else { throw Unexpected() }
        return result
    }

    struct Unexpected: Error {}

    // MARK: - #115

    /// One outlier night (SDNN 15 ms, alcohol or illness) in the fortnight: the next day's score barely moves.
    @Test func oneOutlierNightBarelyMovesTomorrowsScore() throws {
        let clean = try measured(calculator.compute(day: day, today: today(sdnn: 46), history: history()))
        let noisy = try measured(calculator.compute(day: day, today: today(sdnn: 46),
                                                    history: history(sdnn: { $0 == 2 ? 15 : 48 + Double($0 % 5) })))
        #expect(abs(noisy.score - clean.score) < 2)
    }

    @Test func nightsWithASingleSDNNSampleAreSetAside() throws {
        let sparse = history(samples: { [1, 3, 5].contains($0) ? 1 : 4 })
        let result = try measured(calculator.compute(day: day, today: today(), history: sparse))
        #expect(result.insight?.hrvBaselineNights == 11)
        #expect(result.insight?.hrvSetAsideNights == 3)
        #expect(result.calibration == .ready, "The calibration still counts the 14 valid nights")
    }

    /// A watch that measures only once a night keeps its HRV: without 5 well-measured nights, all of them are used.
    @Test func sparseWatchesKeepTheirBaseline() throws {
        let result = try measured(calculator.compute(day: day, today: today(), history: history(samples: { _ in 1 })))
        #expect(result.missing.isEmpty)
        #expect(result.insight?.hrvBaselineNights == 14)
        #expect(result.insight?.hrvSetAsideNights == 0)
    }

    @Test func withoutABaselineNoNightIsCounted() throws {
        let short = Array(history().prefix(3))
        let result = try measured(calculator.compute(day: day, today: today(), history: short))
        #expect(result.insight?.hrvBaselineNights == 0)
    }

    // MARK: - #117

    /// Three nights of 5 h 30 then one night of 8 h: the sleep factor is no longer perfect.
    @Test func threeShortNightsThenAGoodOneLeaveADebt() throws {
        var nights = history()
        for age in 1...3 { nights[age - 1].sleep = .init(asleepMinutes: 330, deepMinutes: 66) }
        let result = try measured(calculator.compute(day: day, today: today(), history: nights))
        #expect(result.factors.first { $0.factor == .sleep }?.score == 79.9375) // 70 % × 100 + 30 % × 33,125
        #expect(result.insight?.sleepDebtMinutes == 321) // 150 × (6 + 5 + 4) / 7
    }

    @Test func noDebtWithoutSleepLastNight() {
        var night = today()
        night.sleep = nil
        #expect(calculator.insight(day: day, today: night, history: history()).sleepDebtMinutes == nil)
    }

    // MARK: - #118

    @Test func theRestingHeartRateSourceIsReported() throws {
        let result = try measured(calculator.compute(day: day, today: today(), history: history()))
        #expect(result.insight?.restingHeartRateSource == .overnightLowest)
        let fallback = try measured(calculator.compute(day: day, today: today(source: .appleNearWake),
                                                       history: history(source: .appleNearWake)))
        #expect(fallback.insight?.restingHeartRateSource == .appleNearWake)
    }

    /// The reference compares what is comparable: a « FC la plus basse » night against nights from the same source.
    @Test func theReferenceUsesNightsOfTheSameSource() throws {
        var nights = history()
        for age in 1...3 {
            nights[age - 1].restingHeartRate = 58
            nights[age - 1].restingHeartRateSource = .appleNearWake
        }
        let result = try measured(calculator.compute(day: day, today: today(rhr: 50), history: nights))
        #expect(result.factors.first { $0.factor == .restingHeartRate }?.baselineValue == 50)
    }

    /// A week of « FC la plus basse » nights (50, Apple at 56), then a night too lightly measured read from Apple (56): it is
    /// compared with the Apple values of the same nights, not with the nighttime minima, and does not lose 13 points for nothing.
    @Test func anAppleNightIsComparedWithTheAppleValuesOfOvernightNights() throws {
        let nights = history(apple: 56)
        let result = try measured(calculator.compute(day: day, today: today(rhr: 56, source: .appleNearWake, apple: 56),
                                                     history: nights))
        #expect(restingHeartRate(result)?.baselineValue == 56)
        #expect(restingHeartRate(result)?.score == 100)
        #expect(result.insight?.restingHeartRateSource == .appleNearWake)
    }

    @Test func anAppleNightWithoutAppleReferenceHasNoRestingHeartRate() throws {
        let result = try measured(calculator.compute(day: day, today: today(rhr: 56, source: .appleNearWake, apple: 56),
                                                     history: history()))
        #expect(result.missing.contains(.restingHeartRate))
        #expect(result.insight?.restingHeartRateSource == nil)
    }

    /// The reverse: a « FC la plus basse » night (50) after an Apple week (56) does not get 100 by default; it compares
    /// its own Apple sample (57) with the Apple nights.
    @Test func anOvernightNightAfterAppleNightsComparesItsAppleValue() throws {
        let nights = history(source: .appleNearWake, rhr: 56, apple: 56)
        let result = try measured(calculator.compute(day: day, today: today(rhr: 50, apple: 57), history: nights))
        #expect(restingHeartRate(result)?.baselineValue == 56)
        #expect(restingHeartRate(result)?.todayValue == 57)
        #expect(result.insight?.restingHeartRateSource == .appleNearWake)
    }

    @Test func anOvernightNightWithoutComparableNightsHasNoRestingHeartRate() throws {
        let nights = history(source: .appleNearWake, rhr: 56, apple: 56)
        let result = try measured(calculator.compute(day: day, today: today(rhr: 50), history: nights))
        #expect(result.missing.contains(.restingHeartRate))
        #expect(calculator.insight(day: day, today: today(rhr: 50), history: nights).restingHeartRateSource == nil)
    }

    // MARK: - #119

    @Test func aCheckInAddsACappedModifierToAMeasuredScore() throws {
        let without = try measured(calculator.compute(day: day, today: today(sdnn: 44, rhr: 54), history: history()))
        let feelingBad = CheckInAnswers(sleep: 0, pain: 0, motivation: 0)
        let with = try measured(calculator.compute(day: day, today: today(sdnn: 44, rhr: 54), history: history(),
                                                   checkIn: feelingBad))
        #expect(with.feeling?.measured == without.score)
        #expect(with.feeling?.points == -5)
        #expect(abs(with.score - (without.score - 5)) < 1e-9)
        #expect(with.category == RecoveryCategory(score: with.score))
        #expect(with.factors == without.factors, "The sub-scores remain those of the measurement")
    }

    @Test func aGoodFeelingNeverLiftsTheCategory() throws {
        let tired = today(sdnn: 30, rhr: 60, asleep: 300)
        let without = try measured(calculator.compute(day: day, today: tired, history: history()))
        let great = CheckInAnswers(sleep: 4, pain: 4, motivation: 4)
        let with = try measured(calculator.compute(day: day, today: tired, history: history(), checkIn: great))
        #expect(with.category == without.category)
        #expect(with.score >= without.score)
    }

    @Test func theWeightedScoreMatchesTheCalculator() throws {
        let result = try measured(calculator.compute(day: day, today: today(sdnn: 44, rhr: 54), history: history()))
        let rebuilt = RecoveryCalculator.weightedScore(result.factors.map { ($0.factor, $0.score) })
        #expect(abs(rebuilt - result.score) < 1e-9)
    }
}
