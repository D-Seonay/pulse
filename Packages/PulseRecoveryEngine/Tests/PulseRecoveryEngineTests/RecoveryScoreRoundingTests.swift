import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// The score is rounded only once, in the engine, before the category (#202): what is displayed and what decides the
/// session are the same number.
@Suite struct RecoveryScoreRoundingTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 20)

    /// The bounds of each category: 89.5 is displayed as « 90 » and so is optimal, 89.49 is displayed as « 89 » and stays normal.
    @Test(arguments: [
        (89.5, 90.0, RecoveryCategory.optimal), (89.49, 89.0, .normal),
        (64.6, 65.0, .normal), (64.5, 65.0, .normal), (64.49, 64.0, .moderateFatigue),
        (39.5, 40.0, .moderateFatigue), (39.49, 39.0, .overreached),
        (99.7, 100.0, .optimal), (0.2, 0.0, .overreached)
    ])
    func theMeasuredScoreIsRoundedBeforeTheCategory(raw: Double, shown: Double, category: RecoveryCategory) {
        let score = RecoveryCalculator.weightedScore([(.hrv, raw)])
        #expect(score == shown)
        #expect(RecoveryCategory(score: score) == category)
    }

    @Test func roundingKeepsTheScoreWithinZeroAndHundred() {
        #expect(RecoveryScore.rounded(100.4) == 100)
        #expect(RecoveryScore.rounded(-0.4) == 0)
        #expect(RecoveryScore.rounded(64.5) == 65)
    }

    /// Whatever the morning, the returned score is a whole number and its category is that of this number, with or without feeling.
    @Test func everyComputedScoreIsWholeAndMatchesItsCategory() throws {
        let history = (1...14).map { offset in
            NightSample(day: TestCalendar.shift(day, by: -offset), sdnnMs: offset.isMultiple(of: 2) ? 47 : 53, restingHeartRate: 52,
                        sleep: .init(asleepMinutes: 440, deepMinutes: 85))
        }
        let checkIns: [CheckInAnswers?] = [nil, .init(sleep: 0, pain: 1, motivation: 2), .init(sleep: 4, pain: 3, motivation: 4)]
        for sdnn in stride(from: 36.0, through: 62.0, by: 0.7) {
            for asleep in [315, 395, 455] {
                for checkIn in checkIns {
                    let today = NightSample(day: day, sdnnMs: sdnn, restingHeartRate: 53.3,
                                            sleep: .init(asleepMinutes: asleep, deepMinutes: 70))
                    guard case .measured(let result) = calculator.compute(day: day, today: today, history: history,
                                                                          checkIn: checkIn) else {
                        Issue.record("measured score expected")
                        return
                    }
                    #expect(result.score == result.score.rounded())
                    #expect(result.category == RecoveryCategory(score: result.score))
                    if let feeling = result.feeling {
                        #expect(feeling.measured == feeling.measured.rounded() && feeling.points == feeling.points.rounded())
                    }
                }
            }
        }
    }

    /// The check-in's estimated score is a whole number too.
    @Test func theCheckInScoreIsWhole() {
        #expect(CheckInScorer.score(.init(sleep: 4, pain: 2, motivation: 1)) == 64) // 63,75
        #expect(CheckInScorer.score(.init(sleep: 2, pain: 3, motivation: 1)) == 53) // 52,5
    }
}
