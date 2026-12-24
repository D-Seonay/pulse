import Foundation
@testable import PulseRecoveryEngine
import Testing

@Suite struct LoadCalculatorTests {
    let calculator = LoadCalculator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 28)
    let start = TestCalendar.day(2026, 11, 1)

    /// A 60 min session at RPE 7 (load 420) every week, offsets 0, 7, 14, 21.
    var weeklySessions: [LoadSession] {
        [0, 7, 14, 21].map { LoadSession(date: TestCalendar.shift(day, by: -$0), minutes: 60, rpe: 7) }
    }

    @Test func steadyLoadIsOptimal() {
        let r = calculator.acwr(sessions: weeklySessions, asOf: day, historyStart: start)
        #expect(r?.acute == 420)
        #expect(r?.chronic == 420)
        #expect(r?.ratio == 1)
        #expect(r?.zone == .optimal)
    }

    @Test func spikeIsRisk() throws {
        let sessions = weeklySessions + [LoadSession(date: TestCalendar.date(2026, 11, 28, 18, 0), minutes: 60, rpe: 8)]
        let r = try #require(calculator.acwr(sessions: sessions, asOf: day, historyStart: start))
        #expect(r.acute == 900)
        #expect(r.chronic == 540)
        #expect(abs(r.ratio - 1.6667) < 1e-4)
        #expect(r.zone == .risk)
    }

    @Test func needsTwentyEightDaysOfHistory() {
        let lateStart = TestCalendar.shift(day, by: -20)
        #expect(calculator.acwr(sessions: weeklySessions, asOf: day, historyStart: lateStart) == nil)
    }

    @Test(arguments: [
        (0.79, ACWRZone.undertraining), (0.8, .optimal), (1.3, .optimal),
        (1.31, .elevated), (1.49, .elevated), (1.5, .risk)
    ])
    func zoneBoundaries(ratio: Double, expected: ACWRZone) {
        #expect(ACWRZone(ratio: ratio) == expected)
    }

    @Test func noChronicLoadReturnsNil() {
        #expect(calculator.acwr(sessions: [], asOf: day, historyStart: start) == nil)
    }

    @Test func sessionLoadIsMinutesTimesRPE() {
        #expect(LoadSession(date: day, minutes: 45, rpe: 6).load == 270)
    }

    private func sessions(daysAgo offsets: [Int], minutes: Double = 60) -> [LoadSession] {
        offsets.map { LoadSession(date: TestCalendar.shift(day, by: -$0), minutes: minutes, rpe: 7) }
    }

    /// The base is read over the two weeks before the acute week, days −20 to −7: it needs 3 sessions.
    @Test func trainingBaseNeedsThreeSessionsBeforeTheAcuteWeek() {
        #expect(LoadCalculator.minimumBaseSessions == 3)
        #expect(calculator.hasTrainingBase(sessions: sessions(daysAgo: [7, 14, 20]), asOf: day))
        #expect(!calculator.hasTrainingBase(sessions: sessions(daysAgo: [7, 20]), asOf: day))
        #expect(!calculator.hasTrainingBase(sessions: sessions(daysAgo: [7, 14, 21]), asOf: day), "Day −21 is outside the baseline")
        #expect(!calculator.hasTrainingBase(sessions: [], asOf: day))
    }

    /// A break then a normal week: the acute week does not make a base, nor do the sessions from before the break.
    @Test func aComebackWeekIsNotATrainingBase() {
        let comeback = sessions(daysAgo: [0, 1, 3, 5, 6])
        #expect(!calculator.hasTrainingBase(sessions: comeback + sessions(daysAgo: [28, 30, 35, 40]), asOf: day))
        // Two weeks of break after a full week: the ratio is 2, and it is still not an overload.
        #expect(!calculator.hasTrainingBase(sessions: comeback + sessions(daysAgo: [21, 23, 25, 27]), asOf: day))
        #expect(!calculator.hasTrainingBase(sessions: comeback + sessions(daysAgo: [8, 28]), asOf: day))
        #expect(calculator.hasTrainingBase(sessions: comeback + sessions(daysAgo: [8, 15, 20]), asOf: day))
    }

    /// A session without load (zero duration) carries nothing: it does not count in the base.
    @Test func sessionsWithoutLoadDoNotMakeABase() {
        let empty = sessions(daysAgo: [10], minutes: 0)
        #expect(!calculator.hasTrainingBase(sessions: sessions(daysAgo: [8, 20]) + empty, asOf: day))
        let lateInTheDay = [LoadSession(date: TestCalendar.date(2026, 11, 21, 21, 30), minutes: 60, rpe: 7),
                            LoadSession(date: TestCalendar.date(2026, 11, 8, 6, 0), minutes: 60, rpe: 7)]
        #expect(calculator.hasTrainingBase(sessions: sessions(daysAgo: [14]) + lateInTheDay, asOf: day),
                "The bounds are counted in calendar days: the evening of the 21st is day −7, the morning of the 8th is day −20")
    }
}
