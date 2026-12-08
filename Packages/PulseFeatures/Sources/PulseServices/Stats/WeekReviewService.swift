import Foundation
import PulseContent
import PulseDomain

/// Les semaines des bilans : la semaine du Planning, du lundi au dimanche (`WeekSchedule.weekStart`).
public enum WeekReviewCalendar {
    /// L'heure, le dimanche, à partir de laquelle l'accueil propose le bilan de la semaine.
    public static let homeEntryHour = 18

    /// Le lundi de la semaine qui se termine : la semaine en cours le dimanche, la semaine d'avant les autres jours. C'est celle
    /// qu'ouvre la notification du dimanche, même touchée le lundi.
    public static func endingWeek(now: Date, calendar: Calendar) -> Date {
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        guard Weekday(date: now, calendar: calendar) != .sunday else { return current }
        return calendar.date(byAdding: .day, value: -7, to: current) ?? current
    }

    /// Les lundis des `count` dernières semaines, de la plus récente à la plus ancienne, à partir de la semaine qui se termine.
    public static func recentWeeks(count: Int, now: Date, calendar: Calendar) -> [Date] {
        let ending = endingWeek(now: now, calendar: calendar)
        return (0..<max(0, count)).compactMap { calendar.date(byAdding: .day, value: -7 * $0, to: ending) }
    }

    /// La semaine que propose l'accueil : la semaine en cours le dimanche à partir de 18 h, la semaine d'avant tout le lundi ;
    /// `nil` les autres jours.
    public static func homeEntryWeek(now: Date, calendar: Calendar) -> Date? {
        switch Weekday(date: now, calendar: calendar) {
        case .sunday: calendar.component(.hour, from: now) >= homeEntryHour ? endingWeek(now: now, calendar: calendar) : nil
        case .monday: endingWeek(now: now, calendar: calendar)
        default: nil
        }
    }
}

/// Le seul chemin vers les bilans de la semaine : lit les dépôts une fois, puis confie le calcul à `WeekReview.make`. Rien n'est
/// stocké : une séance corrigée ou importée change le bilan à la lecture suivante.
public struct WeekReviewService: Sendable {
    /// Le nombre de bilans passés listés dans les Stats.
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
    /// Les meilleurs segments des courses Pulse ; sans cache, les records restent à l'allure moyenne, comme dans les Stats.
    let runEfforts: (any RunBestEffortStore)?
    /// Les autres entraînements d'Apple Santé, pour la décharge proposée ; sans eux, seules les séances comptent.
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

    /// Le bilan de la semaine qui contient `weekStart`.
    public func review(weekStart: Date) async throws -> WeekReview {
        let now = now()
        let input = try await input(from: weekStart, to: weekStart, now: now)
        return WeekReview.make(input, weekStart: weekStart, now: now, calendar: calendar)
    }

    /// Les bilans des `count` dernières semaines, de la plus récente à la plus ancienne, en une lecture. Les semaines finies avant
    /// le début de l'historique (fin de l'onboarding ou première séance) n'en ont pas : rien à y dire.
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

    // MARK: - Interne

    /// Tout ce que lisent les bilans des semaines de `first` à `last` : les séances jusqu'à la fin de la semaine qui suit la
    /// dernière (ou jusqu'à demain), les scores depuis la semaine d'avant la première, les lignes de la semaine datée.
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
        // Toutes les séances : les records remontent à tout l'historique, la décharge proposée aux 28 derniers jours.
        let sessions = try await workouts.sessions(from: .distantPast, to: readEnd)
        let scores = try await recoveries.dailyRecoveries(from: scoresStart, to: lastEnd)
        let overrides = try await scheduledDays.days(from: firstStart, to: nextEnd)
        // Les exercices archivés restent connus : une ancienne séance peut encore les nommer.
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
        let efforts = await runEfforts?.all() ?? [:]
        let extra = await activities?.loadSessions(from: .distantPast, to: tomorrow, excluding: sessions) ?? []
        return WeekReviewInput(profile: profile, program: program, sessions: sessions, recoveries: scores, overrides: overrides,
                               directory: directory, runEfforts: efforts, extraLoad: extra)
    }
}
