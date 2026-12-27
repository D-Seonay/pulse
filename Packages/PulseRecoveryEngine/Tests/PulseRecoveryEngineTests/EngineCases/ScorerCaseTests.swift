import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Generates `shared/engine-cases/scorers.json`: each scorer on a grid of inputs (see `EngineCaseStore`). The grids are
/// built from integer loops so that no floating error accumulates in the inputs.
@Suite struct ScorerCaseTests {
    struct HRVCase: Codable {
        var zScore: Double
        var score: Double
    }

    struct RestingHeartRateCase: Codable {
        var todayBpm: Double
        var baselineMeanBpm: Double
        var score: Double
    }

    struct SleepCase: Codable {
        var asleepMinutes: Int
        var deepMinutes: Int?
        var targetMinutes: Int
        var score: Double
    }

    struct CheckInCase: Codable {
        var sleep: Int
        var pain: Int
        var motivation: Int
        var score: Double
    }

    struct RoundingCase: Codable {
        var raw: Double
        var rounded: Double
    }

    struct FeelingCase: Codable {
        var measured: Double
        var checkInScore: Double
        var points: Double
    }

    struct Cases: Codable {
        var hrvScore: [HRVCase]
        var restingHeartRateScore: [RestingHeartRateCase]
        var sleepScore: [SleepCase]
        var checkInScore: [CheckInCase]
        var recoveryScoreRounded: [RoundingCase]
        var feeling: [FeelingCase]
    }

    @Test func verifyScorerCases() throws {
        let cases = Cases(hrvScore: Self.hrvCases(), restingHeartRateScore: Self.restingHeartRateCases(),
                          sleepScore: Self.sleepCases(), checkInScore: Self.checkInCases(),
                          recoveryScoreRounded: Self.roundingCases(), feeling: Self.feelingCases())
        try EngineCaseStore.verify(cases, at: "scorers.json")
    }

    static func hrvCases() -> [HRVCase] {
        (-40...20).map { tenth in
            let z = Double(tenth) / 10
            return HRVCase(zScore: z, score: HRVScorer.score(zScore: z))
        }
    }

    static func restingHeartRateCases() -> [RestingHeartRateCase] {
        (0...60).map { half in
            let today = 40 + Double(half) / 2
            return RestingHeartRateCase(todayBpm: today, baselineMeanBpm: 50, score: RHRScorer.score(todayBpm: today, baselineMeanBpm: 50))
        }
    }

    static func sleepCases() -> [SleepCase] {
        var cases: [SleepCase] = []
        for target in [420, 480, 540] {
            for asleep in [0, 60, 179, 180, 300, 420, 450, 480, 540, 600] {
                for deep in [nil, 0, 45, 90, 150] as [Int?] {
                    let score = SleepScorer.score(asleepMinutes: asleep, deepMinutes: deep, targetMinutes: target)
                    cases.append(SleepCase(asleepMinutes: asleep, deepMinutes: deep, targetMinutes: target, score: score))
                }
            }
        }
        return cases
    }

    static func checkInCases() -> [CheckInCase] {
        var answers: [CheckInAnswers] = []
        for sleep in 0...4 {
            for pain in 0...4 {
                for motivation in 0...4 {
                    answers.append(CheckInAnswers(sleep: sleep, pain: pain, motivation: motivation))
                }
            }
        }
        answers += [CheckInAnswers(sleep: -1, pain: 2, motivation: 2), CheckInAnswers(sleep: 5, pain: 2, motivation: 2)]
        return answers.map {
            CheckInCase(sleep: $0.sleep, pain: $0.pain, motivation: $0.motivation, score: CheckInScorer.score($0))
        }
    }

    static func roundingCases() -> [RoundingCase] {
        [0, 0.49, 0.5, 64.4, 64.5, 89.5, 99.6, 100.4, -3, 150].map { RoundingCase(raw: $0, rounded: RecoveryScore.rounded($0)) }
    }

    static func feelingCases() -> [FeelingCase] {
        var cases: [FeelingCase] = []
        for measured in [0, 20, 39, 40, 50, 64, 64.6, 65, 80, 89, 90, 100] {
            for checkIn in [0.0, 25, 50, 75, 100] {
                let points = FeelingAdjustment.apply(measured: measured, checkInScore: checkIn).points
                cases.append(FeelingCase(measured: measured, checkInScore: checkIn, points: points))
            }
        }
        return cases
    }
}
