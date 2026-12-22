import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

extension YearReview {
    /// Les trois muscles du bilan.
    static let muscleCount = 3
    /// Les trois plus grands progrès de la page Records.
    static let gainCount = 3
    /// Un mois ne compte pour la FC repos ou la VFC qu'à partir de ce nombre de nuits mesurées : une nuit isolée ne fait pas une
    /// moyenne.
    static let minimumMeasuredDays = 5

    // swiftlint:disable function_parameter_count
    /// Le bilan de `year`, ou `nil` sous `YearReviewCalendar.minimumSessions` séances terminées dans l'année.
    /// `sessions` : tout l'historique jusqu'à la fin de l'année au moins (les records se comparent à ce qui précède) ;
    /// `recoveries` : les scores de l'année ; `fitnessAge` : l'âge de forme aux deux bouts, déjà lu (`fitnessAgeDates`).
    /// `breaks`: the user's training breaks, skipped by the best streak.
    public static func make(year: Int, sessions: [WorkoutSession], recoveries: [DailyRecovery], directory: ExerciseDirectory,
                            weeklyTarget: Int, fitnessAge: YearFitnessAgeChange?, now: Date, calendar: Calendar,
                            breaks: [TrainingBreak] = []) -> YearReview? {
        // Mois et semaines grégoriens, dans le fuseau de l'iPhone (#291).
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

    /// L'annonce du bilan : l'année, ses séances terminées et d'où elle part ; `nil` sous le seuil. `sessions` : l'historique
    /// (la première séance de tout l'historique dit si l'année commence en cours de route).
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

    /// Les deux dates de l'âge de forme : 90 jours après le début de la période (sa première fenêtre complète) et la fin de la
    /// période. `nil` quand la période est trop courte pour deux fenêtres de 90 jours qui ne se recouvrent pas : comparer deux
    /// lectures faites presque des mêmes mesures ne dirait rien.
    public static func fitnessAgeDates(start: Date, end: Date, calendar: Calendar) -> (then: Date, now: Date)? {
        let window = FitnessAgeCalculator.windowDays
        guard let then = calendar.date(byAdding: .day, value: window, to: start),
              let latest = calendar.date(byAdding: .day, value: 1, to: end),
              let earliestNow = calendar.date(byAdding: .day, value: window, to: then), latest >= earliestNow else { return nil }
        // La fin de la période se lit à la fin de son dernier jour : la mesure du soir compte.
        return (then, latest.addingTimeInterval(-1))
    }

    /// Le dernier jour couvert : le 31 décembre une fois l'année finie, aujourd'hui sinon.
    static func lastDay(of interval: DateInterval, now: Date, calendar: Calendar) -> Date {
        let lastInstant = interval.end.addingTimeInterval(-1)
        return calendar.startOfDay(for: min(now, lastInstant))
    }

    // MARK: - Parties

    private static func volume(of sessions: [WorkoutSession]) -> YearVolume? {
        let tonnage = sessions.filter { $0.kind == .strength }.map { max(0, $0.tonnageKg) }.reduce(0, +)
        let run = sessions.filter { $0.kind == .run }.compactMap(\.distanceMeters).map { max(0, $0) }.reduce(0, +)
        let ride = sessions.filter { $0.kind == .ride }.compactMap(\.distanceMeters).map { max(0, $0) }.reduce(0, +)
        guard tonnage > 0 || run > 0 || ride > 0 else { return nil }
        return YearVolume(tonnageKg: tonnage, runMeters: run, rideMeters: ride)
    }

    // swiftlint:disable function_parameter_count
    /// La série et la grille suivent les règles de la vue Assiduité : la série compte musculation et course, la grille montre en
    /// plus les vélos, et le niveau d'un jour suit les quartiles de la charge de l'année.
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

        // La semaine en cours ne compte que si elle est déjà réussie, comme dans Stats : « maintenant » est la fin de la période.
        let streakNow = min(calendar.date(byAdding: .day, value: 1, to: end) ?? end, interval.end).addingTimeInterval(-1)
        return YearRegularity(
            bestStreak: WeekStreak.best(sessions: sessions, target: target, historyStart: start, now: streakNow, calendar: calendar,
                                        breaks: breaks),
            weeklyTarget: target, bestMonth: bestMonth(trained, calendar: calendar), weeks: weeks, trainedDays: trained.count)
    }
    // swiftlint:enable function_parameter_count

    /// Le mois aux jours entraînés les plus nombreux ; à égalité, le plus tôt.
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

    /// Les records battus de l'année d'après `RecordBook` (un exercice dans une séance, comme les records récents de Stats), et
    /// les trois plus grands progrès de 1RM estimé : du « avant » de son premier record de l'année (le meilleur de l'an d'avant,
    /// ou celui de sa première séance pour un exercice découvert dans l'année) au meilleur de l'année. Seules les séances
    /// terminées, celles que l'année compte, apportent un record battu ou un progrès (#282) ; une séance abandonnée reste dans
    /// l'historique auquel elles se comparent, comme sur la page Records.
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

    /// Les séries de travail des séances de musculation, pondérées comme la vue Muscles (1 pour un muscle principal, 0,5 pour un
    /// secondaire).
    private static func muscles(of sessions: [WorkoutSession], directory: ExerciseDirectory) -> [MuscleLoad] {
        let working = sessions.filter { $0.kind == .strength }.flatMap(\.sets).filter { $0.setType != .warmup }
        let weights = SessionRecap.muscleWeights(of: working, directory: directory)
        return Array(MuscleStats.ranked(weights).prefix(muscleCount))
    }

    /// La moyenne du premier et du dernier mois qui ont au moins `minimumMeasuredDays` nuits mesurées ; `nil` sans deux mois
    /// distincts. Les journées estimées par check-in n'ont pas de mesure : elles ne comptent pas.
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
    /// Début compris, fin exclue : `contains` compte la fin, et le 1er janvier à minuit appartient à l'année suivante.
    func holds(_ date: Date) -> Bool {
        start <= date && date < end
    }
}
