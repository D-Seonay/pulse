import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

extension YearReview {
    /// The three muscles of the recap.
    static let muscleCount = 3
    /// The three biggest gains of the Records page.
    static let gainCount = 3
    /// A month counts for resting heart rate or HRV only from this number of measured nights: a single night does not make an
    /// average.
    static let minimumMeasuredDays = 5

    // swiftlint:disable function_parameter_count
    /// The recap of `year`, or `nil` under `YearReviewCalendar.minimumSessions` finished sessions in the year.
    /// `sessions`: the whole history up to the end of the year at least (records are compared with what comes before);
    /// `recoveries`: the year's scores; `fitnessAge`: the fitness age at both ends, already read (`fitnessAgeDates`).
    /// `breaks`: the user's training breaks, skipped by the best streak.
    public static func make(year: Int, sessions: [WorkoutSession], recoveries: [DailyRecovery], directory: ExerciseDirectory,
                            weeklyTarget: Int, fitnessAge: YearFitnessAgeChange?, now: Date, calendar: Calendar,
                            breaks: [TrainingBreak] = []) -> YearReview? {
        // Gregorian months and weeks, in the iPhone's time zone (#291).
        let calendar = YearReviewCalendar.gregorian(calendar)
        guard let summary = summary(year: year, sessions: sessions, now: now, calendar: calendar),
              let interval = YearReviewCalendar.interval(year: year, calendar: calendar) else { return nil }
        let inYear = sessions.filter { $0.status == .completed && interval.holds($0.startedAt) }
        let start = summary.start
        let end = lastDay(of: interval, now: now, calendar: calendar)
        let body = YearBody(restingHeartRate: change(recoveries, interval: interval, calendar: calendar) { $0.restingHeartRate },
                            hrv: change(recoveries, interval: interval, calendar: calendar) { $0.sdnnMs },
                            fitnessAge: fitnessAge)
        return YearReview(
            year: year, start: start, end: end, startsMidYear: summary.startsMidYear, isComplete: summary.isComplete,
            sessions: inYear.count,
            minutes: inYear.compactMap { TrainingLoad.loadSession($0)?.minutes }.reduce(0, +),
            volume: volume(of: inYear),
            regularity: regularity(inYear, target: weeklyTarget, start: start, end: end, interval: interval, calendar: calendar,
                                   breaks: breaks),
            records: records(sessions: sessions, interval: interval, directory: directory, now: now),
            muscles: muscles(of: inYear, directory: directory),
            body: body.restingHeartRate == nil && body.hrv == nil && body.fitnessAge == nil ? nil : body)
    }
    // swiftlint:enable function_parameter_count

    /// The recap announcement: the year, its finished sessions and where it starts; `nil` under the threshold. `sessions`: the
    /// history (the first session of the whole history says whether the year starts midway).
    public static func summary(year: Int, sessions: [WorkoutSession], now: Date, calendar: Calendar) -> YearReviewSummary? {
        let calendar = YearReviewCalendar.gregorian(calendar)
        guard let interval = YearReviewCalendar.interval(year: year, calendar: calendar), interval.start <= now else { return nil }
        let completed = sessions.filter { $0.status == .completed }
        let count = completed.filter { interval.holds($0.startedAt) }.count
        guard count >= YearReviewCalendar.minimumSessions, let first = completed.map(\.startedAt).min() else { return nil }
        let firstDay = calendar.startOfDay(for: first)
        let startsMidYear = firstDay > interval.start
        return YearReviewSummary(year: year, sessions: count, start: startsMidYear ? firstDay : interval.start,
                                 startsMidYear: startsMidYear, isComplete: now >= interval.end)
    }

    /// The two fitness age dates: 90 days after the start of the period (its first full window) and the end of the period.
    /// `nil` when the period is too short for two non-overlapping 90-day windows: comparing two readings made from almost the
    /// same measures would say nothing.
    public static func fitnessAgeDates(start: Date, end: Date, calendar: Calendar) -> (then: Date, now: Date)? {
        let window = FitnessAgeCalculator.windowDays
        guard let then = calendar.date(byAdding: .day, value: window, to: start),
              let latest = calendar.date(byAdding: .day, value: 1, to: end),
              let earliestNow = calendar.date(byAdding: .day, value: window, to: then), latest >= earliestNow else { return nil }
        // The end of the period is read at the end of its last day: the evening measure counts.
        return (then, latest.addingTimeInterval(-1))
    }

    /// The last covered day: December 31 once the year is over, today otherwise.
    static func lastDay(of interval: DateInterval, now: Date, calendar: Calendar) -> Date {
        let lastInstant = interval.end.addingTimeInterval(-1)
        return calendar.startOfDay(for: min(now, lastInstant))
    }

    // MARK: - Parts

    private static func volume(of sessions: [WorkoutSession]) -> YearVolume? {
        let tonnage = sessions.filter { $0.kind == .strength }.map { max(0, $0.tonnageKg) }.reduce(0, +)
        let run = sessions.filter { $0.kind == .run }.compactMap(\.distanceMeters).map { max(0, $0) }.reduce(0, +)
        let ride = sessions.filter { $0.kind == .ride }.compactMap(\.distanceMeters).map { max(0, $0) }.reduce(0, +)
        guard tonnage > 0 || run > 0 || ride > 0 else { return nil }
        return YearVolume(tonnageKg: tonnage, runMeters: run, rideMeters: ride)
    }

    // swiftlint:disable function_parameter_count
    /// The streak and the grid follow the rules of the Consistency view: the streak counts strength and runs, the grid also
    /// shows bike rides, and a day's level follows the quartiles of the year's load.
    private static func regularity(_ sessions: [WorkoutSession], target: Int, start: Date, end: Date, interval: DateInterval,
                                   calendar: Calendar, breaks: [TrainingBreak]) -> YearRegularity {
        let shown = sessions.filter(AttendanceStats.showsInMatrix)
        var loads = [Date: Double]()
        for session in shown {
            loads[calendar.startOfDay(for: session.startedAt), default: 0] += TrainingLoad.loadSession(session)?.load ?? 0
        }
        let trained = Set(loads.keys)
        let thresholds = AttendanceStats.quartiles(of: loads.values.filter { $0 > 0 })
        let lastInstant = interval.end.addingTimeInterval(-1)

        var weeks: [[YearDay]] = []
        var monday = WeekSchedule.weekStart(of: start, calendar: calendar)
        let lastMonday = WeekSchedule.weekStart(of: lastInstant, calendar: calendar)
        while monday <= lastMonday {
            let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
            weeks.append(days.map { day in
                let covered = day >= start && day <= end && interval.holds(day)
                return YearDay(date: day, level: covered ? AttendanceStats.level(trained: trained.contains(day), load: loads[day] ?? 0,
                                                                                 thresholds: thresholds) : nil,
                               isUpcoming: day > end && interval.holds(day))
            })
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: monday), next > monday else { break }
            monday = next
        }

        // The current week counts only if it is already met, like in Stats: « maintenant » is the end of the period.
        let streakNow = min(calendar.date(byAdding: .day, value: 1, to: end) ?? end, interval.end).addingTimeInterval(-1)
        return YearRegularity(
            bestStreak: WeekStreak.best(sessions: sessions, target: target, historyStart: start, now: streakNow, calendar: calendar,
                                        breaks: breaks),
            weeklyTarget: target, bestMonth: bestMonth(trained, calendar: calendar), weeks: weeks, trainedDays: trained.count)
    }
    // swiftlint:enable function_parameter_count

    /// The month with the most trained days; on a tie, the earliest.
    private static func bestMonth(_ trained: Set<Date>, calendar: Calendar) -> YearMonth? {
        var perMonth = [Date: Int]()
        for day in trained {
            guard let month = calendar.dateInterval(of: .month, for: day)?.start else { continue }
            perMonth[month, default: 0] += 1
        }
        return perMonth
            .min { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { YearMonth(month: $0.key, trainedDays: $0.value) }
    }

    /// The year's broken records from `RecordBook` (one exercise in one session, like the recent records of Stats), and the
    /// three biggest estimated 1RM gains: from the « avant » of its first record of the year (the best of the year before,
    /// or that of its first session for an exercise discovered during the year) to the best of the year. Only finished
    /// sessions, those the year counts, bring a broken record or a gain (#282); an abandoned session stays in the history
    /// they are compared with, like on the Records page.
    private static func records(sessions: [WorkoutSession], interval: DateInterval, directory: ExerciseDirectory,
                                now: Date) -> YearRecords? {
        let strength = sessions.filter { $0.kind == .strength && $0.startedAt < interval.end }
        let completed = Set(strength.filter { $0.status == .completed }.map(\.id))
        let entries = RecordBook.compute(sessions: strength, loadKind: directory.loadKind(of:), now: now).sessionRecords
            .filter { interval.holds($0.date) && completed.contains($0.sessionID) }
        guard !entries.isEmpty else { return nil }

        var order: [ExerciseReference] = []
        var gains: [ExerciseReference: YearRecordGain] = [:]
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            guard let criterion = entry.beaten.first(where: { $0.criterion == .estimatedOneRepMax }) else { continue }
            if var gain = gains[entry.exercise] {
                gain.toKg = max(gain.toKg, criterion.value)
                gains[entry.exercise] = gain
            } else if let previous = criterion.previous {
                order.append(entry.exercise)
                gains[entry.exercise] = YearRecordGain(exercise: entry.exercise,
                                                       name: directory.name(of: entry.exercise, fallback: entry.exerciseName),
                                                       fromKg: previous, toKg: criterion.value)
            }
        }
        let ranked = order.compactMap { gains[$0] }
            .filter { $0.gainKg > 0 }
            .sorted { $0.gainKg != $1.gainKg ? $0.gainKg > $1.gainKg : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return YearRecords(beaten: entries.count, gains: Array(ranked.prefix(gainCount)))
    }

    /// The working sets of the strength sessions, weighted like the Muscles view (1 for a primary muscle, 0.5 for a
    /// secondary).
    private static func muscles(of sessions: [WorkoutSession], directory: ExerciseDirectory) -> [MuscleLoad] {
        let working = sessions.filter { $0.kind == .strength }.flatMap(\.sets).filter { $0.setType != .warmup }
        let weights = SessionRecap.muscleWeights(of: working, directory: directory)
        return Array(MuscleStats.ranked(weights).prefix(muscleCount))
    }

    /// The average of the first and the last month that have at least `minimumMeasuredDays` measured nights; `nil` without two
    /// distinct months. Days estimated by check-in have no measure: they do not count.
    private static func change(_ recoveries: [DailyRecovery], interval: DateInterval, calendar: Calendar,
                               value: (DailyRecovery) -> Double?) -> YearBodyChange? {
        var perMonth = [Date: [Double]]()
        var seen = Set<Date>()
        for recovery in recoveries where !recovery.isEstimated && interval.holds(recovery.day) {
            let day = calendar.startOfDay(for: recovery.day)
            guard let measured = value(recovery), measured.isFinite, measured > 0, seen.insert(day).inserted,
                  let month = calendar.dateInterval(of: .month, for: day)?.start else { continue }
            perMonth[month, default: []].append(measured)
        }
        let months = perMonth.filter { $0.value.count >= minimumMeasuredDays }.keys.sorted()
        guard let first = months.first, let last = months.last, first < last,
              let firstValues = perMonth[first], let lastValues = perMonth[last] else { return nil }
        return YearBodyChange(firstMonth: first, first: firstValues.reduce(0, +) / Double(firstValues.count),
                              lastMonth: last, last: lastValues.reduce(0, +) / Double(lastValues.count))
    }
}

private extension DateInterval {
    /// Start included, end excluded: `contains` counts the end, and January 1 at midnight belongs to the next year.
    func holds(_ date: Date) -> Bool {
        start <= date && date < end
    }
}
