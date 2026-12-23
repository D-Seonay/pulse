import Foundation
import PulseDomain
import PulseServices
import Testing

struct AttendanceStatsTests {
    /// Wednesday, November 18, 2026: the current week starts on Monday the 16th.
    private let now = TestClock.date("2026-11-18T12:00")
    private var calendar: Calendar { TestClock.calendar }

    private func day(_ daysAgo: Int, hour: Int = 18) -> Date {
        let start = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now)) ?? now
        return calendar.date(byAdding: .hour, value: hour, to: start) ?? start
    }

    private func session(daysAgo: Int, hour: Int = 18, minutes: Double? = 60, rpe: Double = 5, kind: SessionKind = .strength,
                         status: SessionStatus = .completed) -> WorkoutSession {
        let start = day(daysAgo, hour: hour)
        return WorkoutSession(startedAt: start, endedAt: minutes.map { start.addingTimeInterval($0 * 60) }, kind: kind,
                              source: .pulse, status: status, title: "Séance", overallRPE: rpe, durationMinutes: minutes,
                              createdAt: start, updatedAt: start)
    }

    private func stats(_ sessions: [WorkoutSession], target: Int = 1, historyStart: Date? = TestClock.date("2026-01-05T08:00"),
                       period: StatsPeriod = .month) -> AttendanceStats {
        AttendanceStats.make(sessions: sessions, target: target, historyStart: historyStart, period: period, now: now,
                             calendar: calendar)
    }

    @Test func matrixHasSixteenWeeksOfSevenDays() {
        let result = stats([session(daysAgo: 0)])
        #expect(result.weeks.count == AttendanceStats.matrixWeeks)
        #expect(result.weeks.allSatisfy { $0.count == 7 })
        #expect(result.weeks.last?.first?.date == TestClock.date("2026-11-16T00:00"))
        #expect(result.weeks.first?.first?.date == TestClock.date("2026-08-03T00:00"))
        let today = calendar.startOfDay(for: now)
        let all = result.weeks.flatMap { $0 }
        #expect(all.filter(\.isFuture).count == 4)
        #expect(all.allSatisfy { $0.isFuture == ($0.date > today) })
    }

    @Test func otherWorkoutsMarkTheirDayWithoutChangingLevelsOrCounts() {
        let result = AttendanceStats.make(sessions: [session(daysAgo: 1)], activities: [day(1, hour: 7), day(2, hour: 9)], target: 1,
                                          historyStart: TestClock.date("2026-01-05T08:00"), period: .month, now: now,
                                          calendar: calendar)
        let all = result.weeks.flatMap { $0 }
        let monday = all.first { $0.date == calendar.startOfDay(for: day(2)) }
        let tuesday = all.first { $0.date == calendar.startOfDay(for: day(1)) }
        #expect(monday?.hasActivity == true && monday?.level == 0)
        #expect(tuesday?.hasActivity == true && tuesday?.level == 1)
        #expect(all.filter(\.hasActivity).count == 2)
        #expect(result.sessionsInPeriod == 1 && result.sessionsTotal == 1)
    }

    @Test func levelsFollowQuartiles() {
        // Daily loads 100, 200, 300 and 400 (minutes × RPE).
        let sessions = [
            session(daysAgo: 6, minutes: 20, rpe: 5), session(daysAgo: 5, minutes: 40, rpe: 5),
            session(daysAgo: 4, minutes: 60, rpe: 5), session(daysAgo: 3, minutes: 80, rpe: 5)
        ]
        let result = stats(sessions)
        func level(_ daysAgo: Int) -> Int? {
            let date = calendar.startOfDay(for: day(daysAgo))
            return result.weeks.flatMap { $0 }.first { $0.date == date }?.level
        }
        #expect([6, 5, 4, 3].map(level) == [1, 2, 3, 4])
        #expect(level(2) == 0)
    }

    @Test func aDayWithoutComputableLoadGetsLevelOne() {
        let result = stats([session(daysAgo: 1, minutes: nil), session(daysAgo: 2, minutes: 60)])
        let levels = result.weeks.flatMap { $0 }.filter { $0.level > 0 }.map(\.level)
        #expect(levels.sorted() == [1, 1])
    }

    /// The bike shows in the matrix without counting for the streak or the tiles; an abandoned one does not show.
    @Test func matrixShowsRidesWithoutCountingThemForTheStreak() {
        let sessions = [session(daysAgo: 1, kind: .ride), session(daysAgo: 2, status: .abandoned),
                        session(daysAgo: 3, kind: .ride, status: .abandoned)]
        let result = stats(sessions)
        let active = result.weeks.flatMap { $0 }.filter { $0.level > 0 }
        #expect(active.map(\.date) == [calendar.startOfDay(for: day(1))])
        #expect(result.streak.weeks.allSatisfy { $0.count < 1 } && result.sessionsTotal == 0 && result.sessionsInPeriod == 0)
        #expect(result.firstSession == nil)
    }

    @Test func usualHourIsTheMostFrequent() {
        let sessions = [18, 18, 18, 7, 7].enumerated().map { session(daysAgo: $0.offset, hour: $0.element) }
        #expect(stats(sessions).usualHour == 18)
    }

    @Test func usualHourTieKeepsTheEarliest() {
        let sessions = [session(daysAgo: 1, hour: 19), session(daysAgo: 2, hour: 7)]
        #expect(stats(sessions).usualHour == 7)
    }

    @Test func periodAndTotalsCountTheRightSessions() {
        let sessions = [session(daysAgo: 1, minutes: 60), session(daysAgo: 10, minutes: 30), session(daysAgo: 29, minutes: nil),
                        session(daysAgo: 30, minutes: 90), session(daysAgo: 100, minutes: 45), session(daysAgo: 2, kind: .ride)]
        let result = stats(sessions)
        #expect(result.sessionsInPeriod == 3)
        #expect(result.sessionsTotal == 5)
        #expect(result.firstSession == day(100))
        // The session with no duration is ignored in the average.
        #expect(result.averageMinutes == 45)
    }

    @Test func regularityIgnoresWeeksBeforeHistory() {
        // 90-day period, history since Monday, November 2: weeks of the 2nd, the 9th (succeeded) and the current one (failed,
        // excluded); the earlier ones are ignored.
        let sessions = [session(daysAgo: 14), session(daysAgo: 8)]
        let result = stats(sessions, historyStart: TestClock.date("2026-11-04T08:00"), period: .quarter)
        #expect(result.regularity == 1)
        let withMiss = stats([session(daysAgo: 8)], historyStart: TestClock.date("2026-11-04T08:00"), period: .quarter)
        #expect(withMiss.regularity == 0.5)
    }

    @Test func regularityCountsTheCurrentWeekOnceSuccessful() {
        let result = stats([session(daysAgo: 0)], historyStart: TestClock.date("2026-11-04T08:00"))
        #expect(result.regularity == 1.0 / 3.0)
    }

    @Test func regularityFollowsThePeriod() {
        // 7 days: the weeks of the 9th and the 16th; the week of the 9th succeeded, the current week excluded.
        let result = stats([session(daysAgo: 8)], period: .week)
        #expect(result.regularity == 1)
    }

    @Test func emptyHistory() {
        let result = stats([], historyStart: nil)
        #expect(result.weeks.count == 16 && result.weeks.allSatisfy { $0.count == 7 && $0.allSatisfy { $0.level == 0 } })
        #expect(result.sessionsInPeriod == 0 && result.sessionsTotal == 0)
        #expect(result.firstSession == nil && result.averageMinutes == nil && result.usualHour == nil)
        #expect(result.regularity == nil && result.best == nil && result.streak.streak == 0)
    }
}
