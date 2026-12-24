import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

extension WeekReview {
    /// The number of muscle groups in the recap.
    public static let topGroupCount = 3

    /// The recap of the week that contains `weekStart`. The figures come from the Stats view functions called on the
    /// « 7 jours » period that ends on the Sunday of the week: Monday to Sunday, exactly the Planning week. Sessions after the week do
    /// not count (a record broken later does not erase the week's record). `now` decides whether the week is over, whether the
    /// next week is still to come, and the deload in progress or to offer.
    public static func make(_ input: WeekReviewInput, weekStart: Date, now: Date, calendar: Calendar) -> WeekReview {
        let start = WeekSchedule.weekStart(of: weekStart, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        // The Sunday of the week: the « 7 jours » window that ends that day runs from Monday to the following Monday, excluded.
        let sunday = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let period = StatsPeriod.week
        let interval = DateInterval(start: start, end: max(start, end))
        let history = input.sessions.filter { $0.startedAt < end }
        let directory = input.directory

        let load = LoadStats.make(sessions: history, onboardingCompletedAt: input.profile?.onboardingCompletedAt, deloadUntil: nil,
                                  period: period, now: sunday, calendar: calendar)
        let muscles = MuscleStats.make(sessions: history, directory: directory, historyStart: nil, period: period, now: sunday,
                                       calendar: calendar)
        let sessionStats = SessionStats.make(sessions: history, directory: directory, period: period, now: sunday, calendar: calendar)
        let biometry = BiometryStats.make(recoveries: input.recoveries, period: period, now: sunday, calendar: calendar)
        let strengthRecords = strengthRecords(history: history, directory: directory, interval: interval, now: now,
                                              calendar: calendar)

        let inWeek = history.filter { start <= $0.startedAt && $0.startedAt < end }
        let days = WeekSchedule.days(weekStart: start, context: context(input, sessions: inWeek, calendar: calendar), now: now)
        func tally(_ kind: SessionKind, _ routine: RoutineDayKind) -> WeekReviewTally {
            WeekReviewTally(done: inWeek.filter { WeekStreak.counts($0) && $0.kind == kind }.count,
                            planned: days.filter { $0.routine?.kind == routine && $0.state != .paused }.count)
        }

        return WeekReview(
            weekStart: start, isInProgress: now < end,
            strength: tally(.strength, .strength), run: tally(.run, .run),
            workingSets: sessionStats.setTypes.filter { $0.type != .warmup }.reduce(0) { $0 + $1.sets },
            tonnageKg: load.totals.tonnageKg, topGroups: topGroups(muscles.weights), muscleWeights: muscles.weights,
            runMeters: load.totals.runMeters, sleepMinutes: biometry.sleepMinutes?.value,
            sleepGoalMinutes: SleepGoal.minutes(of: input.profile), score: biometry.score,
            records: strengthRecords.lines, recordCount: strengthRecords.count,
            runRecords: RecordStats.runBests(sessions: history, efforts: input.runEfforts, interval: interval).filter(\.isNew),
            nextWeek: nextWeek(input, after: end, now: now, calendar: calendar))
    }

    // MARK: - Internal

    /// What the dated week needs: the active program, its rows, the given sessions and the profile's imposed rest days.
    private static func context(_ input: WeekReviewInput, sessions: [WorkoutSession], calendar: Calendar) -> ScheduleContext {
        ScheduleContext(program: input.program, overrides: input.overrides, sessions: sessions,
                        restWeekdays: input.profile?.restWeekdays ?? [], calendar: calendar,
                        breaks: input.profile?.trainingBreaks ?? [])
    }

    /// The weighted sets grouped by muscle group, the first `topGroupCount`; on a tie, the order of `MuscleGroup.allCases`.
    static func topGroups(_ weights: [Muscle: Double]) -> [WeekReviewGroup] {
        var perGroup: [MuscleGroup: Double] = [:]
        for (muscle, sets) in weights where sets > 0 {
            perGroup[MuscleGroup(muscle), default: 0] += sets
        }
        return MuscleGroup.allCases
            .compactMap { group in perGroup[group].map { WeekReviewGroup(group: group, sets: $0) } }
            .enumerated()
            .sorted { $0.element.sets != $1.element.sets ? $0.element.sets > $1.element.sets : $0.offset < $1.offset }
            .prefix(topGroupCount)
            .map(\.element)
    }

    /// The strength records broken in a session of the week (`RecordBook`, like the recent records of the Records view): the
    /// rows, and their count with no cap.
    private static func strengthRecords(history: [WorkoutSession], directory: ExerciseDirectory, interval: DateInterval, now: Date,
                                        calendar: Calendar) -> (lines: [RecentRecordLine], count: Int) {
        let timeline = RecordBook.compute(sessions: history.filter { $0.kind == .strength }, loadKind: directory.loadKind(of:),
                                          now: now).sessionRecords
            .filter { interval.start <= $0.date && $0.date < interval.end && !$0.beaten.isEmpty }
        let lines = RecentRecords.days(from: timeline, directory: directory, calendar: calendar).flatMap(\.lines)
        return (lines, timeline.count)
    }

    /// The planned sessions of the following week, and its deload; `nil` when that week is already over.
    private static func nextWeek(_ input: WeekReviewInput, after start: Date, now: Date, calendar: Calendar) -> WeekReviewNextWeek? {
        guard let end = calendar.date(byAdding: .day, value: 7, to: start), now < end else { return nil }
        let sessions = input.sessions.filter { start <= $0.startedAt && $0.startedAt < end }
        let days = WeekSchedule.days(weekStart: start, context: context(input, sessions: sessions, calendar: calendar), now: now)
        let planned = days.compactMap { day in
            day.routine.map { WeekReviewPlannedDay(date: day.date, name: $0.name, kind: $0.kind) }
        }
        return WeekReviewNextWeek(weekStart: start, days: planned, deload: deload(input, nextWeekStart: start, now: now,
                                                                                 calendar: calendar))
    }

    /// The deload week of the block that falls in the following week (#247), unless an early deload made it normal; otherwise
    /// an accepted or planned deload still running on the Monday of the following week; otherwise, with no decision in
    /// progress, the one Today offers right now (ratio ≥ 1.5 two days in a row).
    private static func deload(_ input: WeekReviewInput, nextWeekStart: Date, now: Date, calendar: Calendar) -> WeekReviewDeload? {
        if let upcoming = BlockSchedule.upcomingDeload(block: input.program?.block, profile: input.profile, now: now,
                                                       calendar: calendar),
           upcoming.week.start == nextWeekStart, !upcoming.plannedDeloadSkipped {
            return .planned(until: upcoming.week.end)
        }
        switch Deload.status(profile: input.profile, block: input.program?.block, now: now, calendar: calendar) {
        case .active(_, let until), .planned(_, let until):
            return until > nextWeekStart ? .planned(until: until) : nil
        case .declined:
            return nil
        case .none:
            let past = input.sessions.filter { $0.startedAt <= now }
            let historyStart = TrainingLoad.historyStart(sessions: past, onboardingCompletedAt: input.profile?.onboardingCompletedAt)
            let offer = Deload.offer(sessions: past, extra: input.extraLoad.filter { $0.date <= now }, historyStart: historyStart,
                                     profile: input.profile, now: now, calendar: calendar)
            return offer == nil ? nil : .proposed
        }
    }
}
