import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

extension WeekReview {
    /// Le nombre de groupes musculaires du bilan.
    public static let topGroupCount = 3

    /// Le bilan de la semaine qui contient `weekStart`. Les chiffres viennent des fonctions des vues Stats appelées sur la période
    /// « 7 jours » qui finit le dimanche de la semaine : du lundi au dimanche, exactement la semaine du Planning. Les séances
    /// d'après la semaine ne comptent pas (un record battu plus tard n'efface pas celui de la semaine). `now` décide si la
    /// semaine est finie, si la semaine suivante est encore à venir, et la décharge en cours ou à proposer.
    public static func make(_ input: WeekReviewInput, weekStart: Date, now: Date, calendar: Calendar) -> WeekReview {
        let start = WeekSchedule.weekStart(of: weekStart, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        // Le dimanche de la semaine : la fenêtre « 7 jours » qui finit ce jour-là va du lundi au lundi suivant exclu.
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

    // MARK: - Interne

    /// Ce qu'il faut à la semaine datée : le programme actif, ses lignes, les séances données et les repos imposés du profil.
    private static func context(_ input: WeekReviewInput, sessions: [WorkoutSession], calendar: Calendar) -> ScheduleContext {
        ScheduleContext(program: input.program, overrides: input.overrides, sessions: sessions,
                        restWeekdays: input.profile?.restWeekdays ?? [], calendar: calendar,
                        breaks: input.profile?.trainingBreaks ?? [])
    }

    /// Les séries pondérées regroupées par groupe musculaire, les `topGroupCount` premiers ; à égalité, l'ordre de
    /// `MuscleGroup.allCases`.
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

    /// Les records de force battus dans une séance de la semaine (`RecordBook`, comme les records récents de la vue Records) : les
    /// lignes, et leur nombre sans plafond.
    private static func strengthRecords(history: [WorkoutSession], directory: ExerciseDirectory, interval: DateInterval, now: Date,
                                        calendar: Calendar) -> (lines: [RecentRecordLine], count: Int) {
        let timeline = RecordBook.compute(sessions: history.filter { $0.kind == .strength }, loadKind: directory.loadKind(of:),
                                          now: now).sessionRecords
            .filter { interval.start <= $0.date && $0.date < interval.end && !$0.beaten.isEmpty }
        let lines = RecentRecords.days(from: timeline, directory: directory, calendar: calendar).flatMap(\.lines)
        return (lines, timeline.count)
    }

    /// Les séances prévues de la semaine qui suit, et sa décharge ; `nil` quand cette semaine est déjà finie.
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

    /// La semaine de décharge du bloc qui tombe la semaine suivante (#247), sauf si une décharge anticipée l'a rendue normale ;
    /// sinon une décharge acceptée ou prévue qui court encore le lundi de la semaine suivante ; sinon, sans décision en cours,
    /// celle que l'accueil propose en ce moment (ratio ≥ 1,5 deux jours de suite).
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
