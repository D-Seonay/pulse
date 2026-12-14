import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Le score est arrondi une seule fois, dans le moteur, avant la catégorie (#202) : ce qui s'affiche et ce qui décide de la
/// séance sont le même nombre.
@Suite struct RecoveryScoreRoundingTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 20)

    /// Les bornes de chaque catégorie : 89,5 s'affiche « 90 » et vaut donc optimal, 89,49 s'affiche « 89 » et reste normal.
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

    /// Quel que soit le matin, le score rendu est entier et sa catégorie est celle de ce nombre, avec ou sans ressenti.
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
                        Issue.record("score mesuré attendu")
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

    /// Le score estimé du check-in est entier lui aussi.
    @Test func theCheckInScoreIsWhole() {
        #expect(CheckInScorer.score(.init(sleep: 4, pain: 2, motivation: 1)) == 64) // 63,75
        #expect(CheckInScorer.score(.init(sleep: 2, pain: 3, motivation: 1)) == 53) // 52,5
    }
}
