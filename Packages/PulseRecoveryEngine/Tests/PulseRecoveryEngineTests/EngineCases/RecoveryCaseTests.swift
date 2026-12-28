import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Generates the `expected` block of every `shared/engine-cases/recovery/*.json`: a whole day through the recovery
/// calculator, without the cycle (the Android app does not port it). The `input` is written by hand (see the README).
@Suite struct RecoveryCaseTests {
    struct Input: Codable {
        var day: Date
        var today: NightSample
        var history: [NightSample]
        var sleepGoalMinutes: Int
        var checkIn: CheckInAnswers?
    }

    struct FactorCase: Codable {
        var factor: Factor
        var score: Double
        var weight: Double
        var todayValue: Double
        var baselineValue: Double?
    }

    struct FeelingCase: Codable {
        var measured: Double
        var points: Double
    }

    struct InsightCase: Codable {
        var hrvBaselineNights: Int
        var hrvSetAsideNights: Int
        var restingHeartRateSource: RestingHeartRateSource?
        var sleepDebtMinutes: Int?
    }

    struct Expected: Codable {
        /// `"measured"` or `"needsCheckIn"`.
        var outcome: String
        var missing: [Factor]
        var score: Double?
        var category: RecoveryCategory?
        /// `"ready"` or `"calibrating:N"`.
        var calibration: String?
        var factors: [FactorCase]?
        var feeling: FeelingCase?
        var insight: InsightCase?
    }

    struct RecoveryCase: Codable {
        var name: String
        var input: Input
        /// Absent in a new case; written by the Swift engine.
        var expected: Expected?
    }

    @Test func verifyRecoveryCases() throws {
        let paths = try EngineCaseStore.jsonFiles(in: "recovery")
        #expect(paths.count >= 20)
        for path in paths {
            var recoveryCase = try EngineCaseStore.read(RecoveryCase.self, at: path)
            recoveryCase.expected = Self.expected(for: recoveryCase.input)
            try EngineCaseStore.verify(recoveryCase, at: path)
        }
    }

    static func expected(for input: Input) -> Expected {
        let outcome = RecoveryCalculator(calendar: TestCalendar.paris)
            .compute(day: input.day, today: input.today, history: input.history, sleepGoalMinutes: input.sleepGoalMinutes,
                     checkIn: input.checkIn)
        switch outcome {
        case .needsCheckIn(let missing):
            return Expected(outcome: "needsCheckIn", missing: missing)
        case .measured(let result):
            let factors = result.factors.map {
                FactorCase(factor: $0.factor, score: $0.score, weight: $0.weight, todayValue: $0.todayValue,
                           baselineValue: $0.baselineValue)
            }
            let insight = result.insight.map {
                InsightCase(hrvBaselineNights: $0.hrvBaselineNights, hrvSetAsideNights: $0.hrvSetAsideNights,
                            restingHeartRateSource: $0.restingHeartRateSource, sleepDebtMinutes: $0.sleepDebtMinutes)
            }
            return Expected(outcome: "measured", missing: result.missing, score: result.score, category: result.category,
                            calibration: describe(result.calibration), factors: factors,
                            feeling: result.feeling.map { FeelingCase(measured: $0.measured, points: $0.points) },
                            insight: insight)
        }
    }

    static func describe(_ state: CalibrationState) -> String {
        switch state {
        case .ready: "ready"
        case .calibrating(let nights): "calibrating:\(nights)"
        }
    }
}
