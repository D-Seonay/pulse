import Foundation
import PulseDomain
import PulseServices
import Testing

/// Training breaks in the dated week, the streak, regularity and the catch-up offer.
struct TrainingBreakScheduleTests {
    private typealias Fixture = PlanningFixtures
    private let calendar = TestClock.calendar
    private let monday = TestClock.date("2026-11-16T00:00")
    private let wednesdayNoon = TestClock.date("2026-11-18T12:00")

    private func pause(_ first: String, _ last: String, reason: TrainingBreakReason = .vacation) -> TrainingBreak {
        TrainingBreak(reason: reason, firstDay: TestClock.date("\(first)T00:00"), lastDay: TestClock.date("\(last)T00:00"),
                      createdAt: TestClock.date("2026-11-01T08:00"))
    }

    private func week(breaks: [TrainingBreak], sessions: [WorkoutSession] = []) -> [PlanningDay] {
        let context = ScheduleContext(program: Fixture.program(), sessions: sessions, restWeekdays: [.sunday], calendar: calendar,
                                      breaks: breaks)
        return WeekSchedule.days(weekStart: monday, context: context, now: wednesdayNoon)
    }

    @Test func daysInsideABreakArePausedNotMissed() {
        let days = week(breaks: [pause("2026-11-17", "2026-11-19")])
        #expect(days.map(\.state) == [.missed, .paused, .paused, .paused, .planned, .rest, .mandatoryRest])
        #expect(days[1].pause?.reason == .vacation && days[0].pause == nil)
        #expect(!days[2].isMovable, "Nothing is swapped into a break")
    }

    @Test func aSessionDoneDuringABreakStillValidatesTheDay() {
        let days = week(breaks: [pause("2026-11-16", "2026-11-22")], sessions: [Fixture.session("2026-11-16T18:00")])
        #expect(days[0].state == .done)
        #expect(days[1].state == .paused && days[6].state == .paused)
    }

    @Test func theMonthPlansNothingInsideABreak() {
        let context = ScheduleContext(program: Fixture.program(), restWeekdays: [.sunday], calendar: calendar,
                                      breaks: [pause("2026-11-19", "2026-11-20")])
        let grid = MonthCalendar.grid(month: monday, context: context, now: wednesdayNoon)
        let planned = grid.weeks.joined().filter { calendar.isDate($0.date, equalTo: monday, toGranularity: .weekOfYear) }
            .map(\.planned)
        #expect(planned == [nil, nil, .strength, nil, nil, nil, nil], "Wednesday's Legs only; Thursday and Friday are paused")
    }

    @Test func aPausedDayIsNeverCaughtUp() {
        let days = week(breaks: [pause("2026-11-17", "2026-11-17")])
        #expect(!CatchUp.canCatchUp(days[1]))
        #expect(CatchUp.targets(for: days[0], in: days).allSatisfy { $0.day.state != .paused })
    }
}

struct TrainingBreakStreakTests {
    private typealias Fixture = PlanningFixtures
    private let calendar = TestClock.calendar
    private let now = TestClock.date("2026-11-18T12:00")

    private func week(_ monday: String, count: Int) -> [WorkoutSession] {
        let start = TestClock.date("\(monday)T18:00")
        return (0..<count).map { offset in
            var session = Fixture.session("\(monday)T18:00")
            session.startedAt = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            return session
        }
    }

    private func pause(_ first: String, _ last: String) -> TrainingBreak {
        TrainingBreak(reason: .illness, firstDay: TestClock.date("\(first)T00:00"), lastDay: TestClock.date("\(last)T00:00"),
                      createdAt: TestClock.date("2026-11-01T08:00"))
    }

    @Test func aPausedWeekNeitherBreaksNorCountsTheStreak() {
        // Three good weeks, then the week of 2 November only half done during an illness, then a good week.
        let sessions = week("2026-10-12", count: 3) + week("2026-10-19", count: 3) + week("2026-11-02", count: 1)
            + week("2026-11-09", count: 3)
        let history = TestClock.date("2026-10-01T08:00")
        let without = WeekStreak.summary(sessions: sessions, target: 3, historyStart: history, now: now, calendar: calendar)
        #expect(without.streak == 1)
        let breaks = [pause("2026-10-26", "2026-11-04")]
        let with = WeekStreak.summary(sessions: sessions, target: 3, historyStart: history, now: now, calendar: calendar,
                                      breaks: breaks)
        #expect(with.streak == 3)
        #expect(with.weeks.suffix(4).map(\.isPaused) == [true, true, false, false])
        let best = WeekStreak.best(sessions: sessions, target: 3, historyStart: history, now: now, calendar: calendar,
                                   breaks: breaks)
        #expect(best?.weeks == 3 && best?.firstWeek == TestClock.date("2026-10-12T00:00"))
    }

    @Test func aSuccessfulWeekTouchedByABreakStillCounts() {
        let sessions = week("2026-11-02", count: 3) + week("2026-11-09", count: 3)
        let result = WeekStreak.summary(sessions: sessions, target: 3, historyStart: TestClock.date("2026-10-01T08:00"), now: now,
                                        calendar: calendar, breaks: [pause("2026-11-08", "2026-11-08")])
        #expect(result.streak == 2)
        #expect(result.weeks.suffix(3).map(\.isPaused) == [false, false, false])
    }

    @Test func regularityLeavesPausedWeeksOut() {
        let sessions = week("2026-11-02", count: 3)
        let history = TestClock.date("2026-11-02T08:00")
        let without = AttendanceStats.make(sessions: sessions, target: 3, historyStart: history, period: .quarter, now: now,
                                           calendar: calendar)
        #expect(without.regularity == 0.5)
        let with = AttendanceStats.make(sessions: sessions, target: 3, historyStart: history, period: .quarter, now: now,
                                        calendar: calendar, breaks: [pause("2026-11-09", "2026-11-15")])
        #expect(with.regularity == 1)
        #expect(with.streak.streak == 1)
    }
}

/// The illness comeback: the first session of each exercise after an illness break.
struct IllnessReturnTests {
    private let calendar = TestClock.calendar
    private let squat = ExerciseReference.content(id: "back-squat")
    private let bench = ExerciseReference.content(id: "bench-press")

    private func pause(_ first: String, _ last: String, reason: TrainingBreakReason = .illness) -> TrainingBreak {
        TrainingBreak(reason: reason, firstDay: TestClock.date("\(first)T00:00"), lastDay: TestClock.date("\(last)T00:00"),
                      createdAt: TestClock.date("2026-11-01T08:00"))
    }

    private func recent(_ date: String) -> [RecentExerciseSession] {
        [RecentExerciseSession(startedAt: TestClock.date(date), sets: [])]
    }

    @Test func exercisesLastDoneBeforeTheIllnessComeBackLighter() {
        let recent = [squat: recent("2026-11-05T18:00"), bench: recent("2026-11-17T18:00")]
        let result = IllnessReturn.exercises(recent: recent, breaks: [pause("2026-11-09", "2026-11-15")],
                                             start: TestClock.date("2026-11-18T18:00"), calendar: calendar)
        #expect(result == [squat], "Bench was already done after the break")
    }

    @Test func onlyIllnessBreaksThatEndedRecentlyCount() {
        let recent = [squat: recent("2026-10-01T18:00")]
        let start = TestClock.date("2026-11-18T18:00")
        #expect(IllnessReturn.exercises(recent: recent, breaks: [pause("2026-11-09", "2026-11-15", reason: .vacation)],
                                        start: start, calendar: calendar).isEmpty)
        #expect(IllnessReturn.exercises(recent: recent, breaks: [pause("2026-10-10", "2026-10-15")], start: start,
                                        calendar: calendar).isEmpty, "Ended more than 28 days ago")
        #expect(IllnessReturn.exercises(recent: recent, breaks: [pause("2026-11-17", "2026-11-20")], start: start,
                                        calendar: calendar).isEmpty, "Still running")
    }
}
