import Foundation
import PulseDomain

/// A moment of the day on the supplements screen (spec M5 §4), in display order.
public enum SupplementMoment: Int, Sendable, CaseIterable, Comparable {
    case morning
    case afternoon
    case workout
    case evening

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// A supplement due on a given day: its moment, its planned time, and its intake of the day if taken.
public struct SupplementDueItem: Sendable, Equatable, Identifiable {
    public var supplement: Supplement
    public var moment: SupplementMoment
    /// Minutes after midnight.
    public var plannedMinutes: Int
    /// The last intake of the day; `nil` until it is taken.
    public var intake: SupplementIntake?
    /// True when the time of an « après la séance » supplement comes from the actual end of the day's session.
    public var isWorkoutFinished: Bool

    public var id: UUID { supplement.id }
    public var isTaken: Bool { intake != nil }

    public init(supplement: Supplement, moment: SupplementMoment, plannedMinutes: Int, intake: SupplementIntake? = nil,
                isWorkoutFinished: Bool = false) {
        self.supplement = supplement
        self.moment = moment
        self.plannedMinutes = plannedMinutes
        self.intake = intake
        self.isWorkoutFinished = isWorkoutFinished
    }
}

/// What is known to schedule the supplements (spec M5 §4): the supplements, the intakes, the active program's training
/// days and the recent sessions. Pure: times and days come from the given calendar.
public struct SupplementSchedule: Sendable {
    /// Usual session time without history: 18:00.
    public static let defaultSessionMinutes = 18 * 60
    /// Lead of an « avant la séance » supplement.
    public static let beforeWorkoutLeadMinutes = 30
    /// Assumed duration of a session not yet finished, to place « après la séance ».
    public static let assumedSessionMinutes = 60
    static let habitualSampleSize = 10
    static let habitualWindowDays = 60

    public var supplements: [Supplement]
    public var intakes: [SupplementIntake]
    public var trainingWeekdays: Set<Weekday>
    /// The days of the dated week (Planning moves, anti-interference rules, spec M6 §4 and §9), by local midnight: true when a
    /// session is planned there. A day present here replaces `trainingWeekdays`.
    public var plannedTrainingDays: [Date: Bool]
    /// The recent sessions, of all kinds and statuses; the planner picks the ones that count.
    public var sessions: [WorkoutSession]
    /// The habitual fall-asleep time (`HabitualBedtime`), in minutes after midnight; `nil` under 5 nights.
    public var habitualBedtimeMinutes: Int?
    /// The « au coucher » supplements that follow the nights.
    public var followingNights: Set<UUID>
    public var calendar: Calendar

    public init(supplements: [Supplement], intakes: [SupplementIntake], trainingWeekdays: Set<Weekday>,
                plannedTrainingDays: [Date: Bool] = [:], sessions: [WorkoutSession], habitualBedtimeMinutes: Int? = nil,
                followingNights: Set<UUID> = [], calendar: Calendar) {
        self.supplements = supplements
        self.intakes = intakes
        self.trainingWeekdays = trainingWeekdays
        self.plannedTrainingDays = plannedTrainingDays
        self.sessions = sessions
        self.habitualBedtimeMinutes = habitualBedtimeMinutes
        self.followingNights = followingNights
        self.calendar = calendar
    }

    /// The days when the program places a routine, Monday = index 0 of `weekLayout`.
    public static func trainingWeekdays(of program: Program?) -> Set<Weekday> {
        guard let program else { return [] }
        return Set(program.weekLayout.enumerated().compactMap { index, routine in
            routine != nil && Weekday.allCases.indices.contains(index) ? Weekday.allCases[index] : nil
        })
    }

    /// The days of `overrides` that apply to `program`, by local midnight: true when the row places a session there.
    public static func plannedTrainingDays(of program: Program?, overrides: [ScheduledDay],
                                           calendar: Calendar) -> [Date: Bool] {
        guard let program else { return [:] }
        var days: [Date: Bool] = [:]
        for line in overrides where line.programID == nil || line.programID == program.id {
            let day = calendar.startOfDay(for: line.date)
            days[day] = TodayPlanner.routineDay(of: program, on: day, calendar: calendar, overrides: overrides) != nil
        }
        return days
    }

    // MARK: - Day

    /// The supplements due that day, by moment, planned time, then order.
    public func items(on day: Date) -> [SupplementDueItem] {
        let start = calendar.startOfDay(for: day)
        let finishedEnd = workoutEndMinutes(on: start)
        return supplements.filter { isDue($0, on: start) }.map { supplement in
            let minutes = plannedMinutes(of: supplement, on: start)
            return SupplementDueItem(supplement: supplement, moment: Self.moment(of: supplement, plannedMinutes: minutes),
                                     plannedMinutes: minutes, intake: latestIntake(of: supplement.id, on: start),
                                     isWorkoutFinished: supplement.timing == .afterWorkout && finishedEnd != nil)
        }
        .sorted { lhs, rhs in
            if lhs.moment != rhs.moment { return lhs.moment < rhs.moment }
            if lhs.plannedMinutes != rhs.plannedMinutes { return lhs.plannedMinutes < rhs.plannedMinutes }
            return lhs.supplement.order < rhs.supplement.order
        }
    }

    /// Is the supplement due that day: not archived, already created, and planned on that day of the week.
    public func isDue(_ supplement: Supplement, on day: Date) -> Bool {
        let start = calendar.startOfDay(for: day)
        guard !supplement.isArchived, calendar.startOfDay(for: supplement.createdAt) <= start else { return false }
        switch supplement.days {
        case .everyDay: return true
        case .custom: return supplement.customWeekdays.contains(Weekday(date: start, calendar: calendar))
        case .trainingDays: return isTrainingDay(start)
        }
    }

    /// A training day: the actual week places a routine there (the dated week, otherwise the template week), or a finished or
    /// in-progress session started there.
    public func isTrainingDay(_ day: Date) -> Bool {
        let planned = plannedTrainingDays[calendar.startOfDay(for: day)]
            ?? trainingWeekdays.contains(Weekday(date: day, calendar: calendar))
        return planned || !trainingSessions(on: day).isEmpty
    }

    /// The supplement's last intake that day.
    public func latestIntake(of supplementID: UUID, on day: Date) -> SupplementIntake? {
        intakes.filter { $0.supplementID == supplementID && calendar.isDate($0.takenAt, inSameDayAs: day) }
            .max { $0.takenAt < $1.takenAt }
    }

    /// The supplement's planned time that day, in minutes after midnight (spec M5 §4).
    public func plannedMinutes(of supplement: Supplement, on day: Date) -> Int {
        switch supplement.timing {
        case .fixedTime: return supplement.timeOfDayMinutes ?? 8 * 60
        case .bedtime: return bedtimeMinutes(of: supplement)
        case .beforeWorkout: return max(0, workoutStartMinutes(on: day) - Self.beforeWorkoutLeadMinutes)
        case .afterWorkout:
            return workoutEndMinutes(on: day) ?? min(24 * 60 - 1, workoutStartMinutes(on: day) + Self.assumedSessionMinutes)
        }
    }

    /// True when the « au coucher » supplement follows the nights and there are enough of them for a habitual time.
    public func followsNights(_ supplement: Supplement) -> Bool {
        supplement.timing == .bedtime && followingNights.contains(supplement.id) && habitualBedtimeMinutes != nil
    }

    /// The time of an « au coucher » supplement: 30 min before the habitual fall-asleep time if it follows the nights and there
    /// are enough of them, otherwise its fixed time (22:30 without a time).
    private func bedtimeMinutes(of supplement: Supplement) -> Int {
        if followingNights.contains(supplement.id), let habitualBedtimeMinutes {
            return HabitualBedtime.reminderMinutes(habitual: habitualBedtimeMinutes)
        }
        return supplement.timeOfDayMinutes ?? 22 * 60 + 30
    }

    /// The display moment of a supplement at that time.
    public static func moment(of supplement: Supplement, plannedMinutes: Int) -> SupplementMoment {
        switch supplement.timing {
        case .beforeWorkout, .afterWorkout: .workout
        case .bedtime: .evening
        case .fixedTime:
            switch plannedMinutes {
            case ..<(12 * 60): .morning
            case ..<(18 * 60): .afternoon
            default: .evening
            }
        }
    }

    // MARK: - Session

    /// The start time of the day's session if it started, otherwise the habitual time.
    public func workoutStartMinutes(on day: Date) -> Int {
        if let first = trainingSessions(on: day).min(by: { $0.startedAt < $1.startedAt }) {
            return minutes(of: first.startedAt)
        }
        return habitualSessionMinutes(before: day)
    }

    /// The end time of the last session finished that day; `nil` until none is finished.
    public func workoutEndMinutes(on day: Date) -> Int? {
        workoutEnd(on: day).map(minutes(of:))
    }

    /// The end of the last session finished that day.
    public func workoutEnd(on day: Date) -> Date? {
        trainingSessions(on: day).filter { $0.status == .completed }.compactMap(\.endedAt).max()
    }

    /// The median of the start times of the last 10 finished strength sessions over the 60 days before that day, to the
    /// nearest quarter hour; 18:00 without history.
    public func habitualSessionMinutes(before day: Date) -> Int {
        let start = calendar.startOfDay(for: day)
        guard let windowStart = calendar.date(byAdding: .day, value: -Self.habitualWindowDays, to: start) else {
            return Self.defaultSessionMinutes
        }
        let recent = sessions
            .filter { $0.kind == .strength && $0.status == .completed && $0.startedAt >= windowStart && $0.startedAt < start }
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(Self.habitualSampleSize)
            .map { minutes(of: $0.startedAt) }
            .sorted()
        guard !recent.isEmpty else { return Self.defaultSessionMinutes }
        let middle = recent.count / 2
        let median = recent.count.isMultiple(of: 2) ? (recent[middle - 1] + recent[middle]) / 2 : recent[middle]
        return Int((Double(median) / 15).rounded()) * 15
    }

    /// The finished or in-progress strength sessions started that day. A run read from Apple Health (spec M6 §3) is not a
    /// Pulse session: it does not make a day a « d'entraînement » day and does not move the reminders around the session.
    private func trainingSessions(on day: Date) -> [WorkoutSession] {
        sessions.filter {
            $0.kind == .strength && ($0.status == .completed || $0.status == .inProgress)
                && calendar.isDate($0.startedAt, inSameDayAs: day)
        }
    }

    private func minutes(of date: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
