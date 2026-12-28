import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Generates `shared/engine-cases/hrv-baseline.json` and `shared/engine-cases/sleep-debt.json` (see `EngineCaseStore`).
@Suite struct BaselineAndDebtCaseTests {
    struct ZScoreCase: Codable {
        var valueMs: Double
        var zScore: Double
    }

    struct BaselineResult: Codable {
        var center: Double
        var spread: Double
        var nights: Int
        var typicalMs: Double
        var zScores: [ZScoreCase]
    }

    struct BaselineCase: Codable {
        var name: String
        var valuesMs: [Double]
        /// Absent when there is no baseline.
        var result: BaselineResult?
    }

    struct BaselineCases: Codable {
        var cases: [BaselineCase]
    }

    struct DebtNight: Codable {
        var age: Int
        var asleepMinutes: Int
    }

    struct DebtCase: Codable {
        var name: String
        var nights: [DebtNight]
        var goalMinutes: Int
        var minutes: Int
        var score: Double
    }

    struct SleepFactorCase: Codable {
        var lastNightScore: Double
        var debtScore: Double
        var factor: Double
    }

    struct DebtCases: Codable {
        var minutes: [DebtCase]
        var sleepFactor: [SleepFactorCase]
    }

    @Test func verifyHRVBaselineCases() throws {
        let inputs: [(String, [Double])] = [
            ("four-nights", [50, 52, 48, 51]),
            ("five-identical", [50, 50, 50, 50, 50]),
            ("odd-count", [40, 45, 50, 55, 60, 65, 70]),
            ("even-count", [40, 45, 50, 55, 60, 65]),
            ("outlier", [50, 51, 49, 50, 52, 120]),
            ("invalid-values-filtered", [0, -5, 301, 50, 51, 49, 50, 52]),
            ("boundary-300", [300, 290, 280, 270, 260])
        ]
        let cases = inputs.map { name, values in
            let result = HRVBaseline(sdnnValuesMs: values).map { baseline in
                BaselineResult(center: baseline.center, spread: baseline.spread, nights: baseline.nights,
                               typicalMs: baseline.typicalSDNNMs,
                               zScores: [30.0, 50, 80].map { ZScoreCase(valueMs: $0, zScore: baseline.zScore(sdnnMs: $0)) })
            }
            return BaselineCase(name: name, valuesMs: values, result: result)
        }
        try EngineCaseStore.verify(BaselineCases(cases: cases), at: "hrv-baseline.json")
    }

    @Test func verifySleepDebtCases() throws {
        let everyNight = (0...6).map { ($0, 450) }
        let minutes = [
            Self.debtCase("empty", [], goal: 480),
            Self.debtCase("one-hour-short-last-night", [(0, 420)], goal: 480),
            Self.debtCase("thirty-short-every-night", everyNight, goal: 480),
            Self.debtCase("surplus-repays-half", [(0, 540), (1, 420)], goal: 480),
            Self.debtCase("incomplete-night-ignored", [(0, 120), (1, 420)], goal: 480),
            Self.debtCase("outside-window-ignored", [(-1, 300), (7, 300), (0, 480)], goal: 480),
            // 31 − 1 × 0.5 = exactly 30.5: half away from zero gives 31, half to even would give 30.
            Self.debtCase("rounds-half-up", [(0, 449), (0, 481)], goal: 480),
            Self.debtCase("goal-420", everyNight, goal: 420),
            Self.debtCase("goal-540", everyNight, goal: 540)
        ]
        let factors = [(100.0, 100.0), (80, 50), (0, 100)].map {
            SleepFactorCase(lastNightScore: $0.0, debtScore: $0.1, factor: SleepDebt.sleepFactor(lastNightScore: $0.0, debtScore: $0.1))
        }
        try EngineCaseStore.verify(DebtCases(minutes: minutes, sleepFactor: factors), at: "sleep-debt.json")
    }

    /// `nights`: (age in days, minutes asleep) pairs.
    static func debtCase(_ name: String, _ nights: [(Int, Int)], goal: Int) -> DebtCase {
        let debt = SleepDebt.minutes(nights: nights.map { SleepDebt.Night(age: $0.0, asleepMinutes: $0.1) }, goalMinutes: goal)
        return DebtCase(name: name, nights: nights.map { DebtNight(age: $0.0, asleepMinutes: $0.1) }, goalMinutes: goal,
                        minutes: debt, score: SleepDebt.score(debtMinutes: debt, goalMinutes: goal))
    }
}
