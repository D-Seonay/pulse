import Foundation
import PulseContent
import PulseDomain

/// The recap weeks: the Planning week, from Monday to Sunday (`WeekSchedule.weekStart`).
public enum WeekReviewCalendar {
    /// The hour, on Sunday, from which Today offers the week's recap.
    public static let homeEntryHour = 18

    /// The Monday of the week that is ending: the current week on Sunday, the week before on the other days. It is the one the
    /// Sunday notification opens, even when tapped on Monday.
    public static func endingWeek(now: Date, calendar: Calendar) -> Date {
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        guard Weekday(date: now, calendar: calendar) != .sunday else { return current }
        return calendar.date(byAdding: .day, value: -7, to: current) ?? current
    }

    /// The Mondays of the last `count` weeks, from the most recent to the oldest, starting from the week that is ending.
    public static func recentWeeks(count: Int, now: Date, calendar: Calendar) -> [Date] {
        let ending = endingWeek(now: now, calendar: calendar)
        return (0..<max(0, count)).compactMap { calendar.date(byAdding: .day, value: -7 * $0, to: ending) }
    }

    /// The week Today offers: the current week on Sunday from 18:00, the week before all Monday; `nil` on other days.
    public static func homeEntryWeek(now: Date, calendar: Calendar) -> Date? {
        switch Weekday(date: now, calendar: calendar) {
        case .sunday: calendar.component(.hour, from: now) >= homeEntryHour ? endingWeek(now: now, calendar: calendar) : nil
        case .monday: endingWeek(now: now, calendar: calendar)
        default: nil
        }
    }
}

/// The only path to the week recaps: reads the repositories once, then hands the computation to `WeekReview.make`. Nothing
/// is stored: a corrected or imported session changes the recap at the next read.
public struct WeekReviewService: Sendable {
    /// The number of past recaps listed in Stats.
    public static let recentCount = 8

    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let workouts: any WorkoutRepository
    let scheduledDays: any ScheduledDayRepository
    let recoveries: any RecoveryRepository
    let userExercises: any UserExerciseRepository
    let library: ContentLibrary
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// The best segments of Pulse runs; without a cache, records stay at the average pace, like in Stats.
    let runEfforts: (any RunBestEffortStore)?
    /// The other Apple Health workouts, for the offered deload; without them, only the sessions count.
    let activities: HealthActivities?

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, workouts: any WorkoutRepository,
                scheduledDays: any ScheduledDayRepository, recoveries: any RecoveryRepository,
                userExercises: any UserExerciseRepository, library: ContentLibrary, calendar: Calendar,
                now: @escaping @Sendable () -> Date, runEfforts: (any RunBestEffortStore)? = nil,
                activities: HealthActivities? = nil) {
        self.profiles = profiles
        self.programs = programs
        self.workouts = workouts
        self.scheduledDays = scheduledDays
        self.recoveries = recoveries
        self.userExercises = userExercises
        self.library = library
        self.calendar = calendar
        self.now = now
        self.runEfforts = runEfforts
        self.activities = activities
    }

    /// The recap of the week that contains `weekStart`.
    public func review(weekStart: Date) async throws -> WeekReview {
        let now = now()
        let input = try await input(from: weekStart, to: weekStart, now: now)
        return WeekReview.make(input, weekStart: weekStart, now: now, calendar: calendar)
    }

    /// The recaps of the last `count` weeks, from the most recent to the oldest, in one read. Weeks that ended before the start
    /// of the history (end of onboarding or first session) have none: nothing to say there.
    public func recentReviews(count: Int = WeekReviewService.recentCount) async throws -> [WeekReview] {
        let now = now()
        let weeks = WeekReviewCalendar.recentWeeks(count: count, now: now, calendar: calendar)
        guard let newest = weeks.first, let oldest = weeks.last else { return [] }
        let input = try await input(from: oldest, to: newest, now: now)
        let historyStart = ([input.profile?.onboardingCompletedAt] + [input.sessions.map(\.startedAt).min()]).compactMap { $0 }.min()
        guard let historyStart else { return [] }
        let firstWeek = WeekSchedule.weekStart(of: historyStart, calendar: calendar)
        return weeks.filter { $0 >= firstWeek }.map { WeekReview.make(input, weekStart: $0, now: now, calendar: calendar) }
    }

    // MARK: - Internal

    /// Everything the recaps of the weeks from `first` to `last` read: the sessions up to the end of the week after the last
    /// one (or up to tomorrow), the scores since the week before the first, the dated week's rows.
    private func input(from first: Date, to last: Date, now: Date) async throws -> WeekReviewInput {
        let firstStart = WeekSchedule.weekStart(of: first, calendar: calendar)
        let lastStart = WeekSchedule.weekStart(of: last, calendar: calendar)
        let lastEnd = calendar.date(byAdding: .day, value: 7, to: lastStart) ?? lastStart
        let nextEnd = calendar.date(byAdding: .day, value: 14, to: lastStart) ?? lastStart
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let readEnd = max(nextEnd, tomorrow)
        let scoresStart = calendar.date(byAdding: .day, value: -7, to: firstStart) ?? firstStart

        let profile = try await profiles.load()
        let program: Program? = if let id = profile?.activeProgramID { try await programs.program(id: id) } else { nil }
        // All the sessions: records go back to the whole history, the offered deload to the last 28 days.
        let sessions = try await workouts.sessions(from: .distantPast, to: readEnd)
        let scores = try await recoveries.dailyRecoveries(from: scoresStart, to: lastEnd)
        let overrides = try await scheduledDays.days(from: firstStart, to: nextEnd)
        // Archived exercises stay known: an old session may still name them.
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let efforts = await runEfforts?.all() ?? [:]
        let extra = await activities?.loadSessions(from: .distantPast, to: tomorrow, excluding: sessions) ?? []
        return WeekReviewInput(profile: profile, program: program, sessions: sessions, recoveries: scores, overrides: overrides,
                               directory: directory, runEfforts: efforts, extraLoad: extra)
    }
}
