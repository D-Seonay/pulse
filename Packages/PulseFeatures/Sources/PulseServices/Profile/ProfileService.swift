import Foundation
import PulseContent
import PulseDomain

/// What the Profile page shows at the top: identity, streak, morning score, records and showcase.
public struct ProfileSummary: Sendable, Equatable {
    public var firstName: String?
    /// The counted sessions (`WeekStreak.counts`).
    public var sessionsTotal: Int
    public var firstSession: Date?
    public var streakWeeks: Int
    /// Today's score; `nil` with no score today.
    public var morningScore: Double?
    /// Today's score is estimated from the morning questionnaire, for lack of measurements; false with no score.
    public var morningScoreIsEstimated: Bool
    /// The lifts of the records wall (`RecordStats.wall`): the base lifts that have a record, then the most practiced exercises
    /// that have one, four at most.
    public var wallLifts: [StrengthRecordLine]
    /// Always three lines, one per distance.
    public var runs: [RunBest]
    public var badges: BadgeShelf

    public init(firstName: String?, sessionsTotal: Int, firstSession: Date?, streakWeeks: Int, morningScore: Double?,
                morningScoreIsEstimated: Bool = false, wallLifts: [StrengthRecordLine], runs: [RunBest], badges: BadgeShelf) {
        self.firstName = firstName
        self.sessionsTotal = sessionsTotal
        self.firstSession = firstSession
        self.streakWeeks = streakWeeks
        self.morningScore = morningScore
        self.morningScoreIsEstimated = morningScoreIsEstimated
        self.wallLifts = wallLifts
        self.runs = runs
        self.badges = badges
    }
}

/// Assembles the profile summary from the repositories, like `StatsService`: nothing is stored (spec M7 §13).
public struct ProfileService: Sendable {
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let workouts: any WorkoutRepository
    let recoveries: any RecoveryRepository
    let records: any PersonalRecordRepository
    let userExercises: any UserExerciseRepository
    let library: ContentLibrary
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// The best segments of Pulse runs, computed at the day run; without a cache, records stay at the average pace.
    let runEfforts: (any RunBestEffortStore)?

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, workouts: any WorkoutRepository,
                recoveries: any RecoveryRepository, records: any PersonalRecordRepository, userExercises: any UserExerciseRepository,
                library: ContentLibrary, calendar: Calendar, now: @escaping @Sendable () -> Date,
                runEfforts: (any RunBestEffortStore)? = nil) {
        self.runEfforts = runEfforts
        self.profiles = profiles
        self.programs = programs
        self.workouts = workouts
        self.recoveries = recoveries
        self.records = records
        self.userExercises = userExercises
        self.library = library
        self.calendar = calendar
        self.now = now
    }

    public func summary() async throws -> ProfileSummary {
        let now = now()
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let profile = try await profiles.load()
        let program = try await activeProgram(of: profile)
        let sessions = try await workouts.sessions(from: .distantPast, to: tomorrow)
        let recovery = try await recoveries.dailyRecoveries(from: today, to: tomorrow).first
        let personalRecords = try await records.records(for: nil)
        // Archived exercises stay known: an old session can still name them.
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))

        let historyStart = ([profile?.onboardingCompletedAt] + [sessions.map(\.startedAt).min()]).compactMap { $0 }.min()
        let target = WeekStreak.target(program: program, profile: profile)
        let counted = sessions.filter(WeekStreak.counts)
        let efforts = await runEfforts?.all() ?? [:]
        let recordStats = RecordStats.make(records: personalRecords, sessions: sessions, directory: directory, period: .year,
                                           now: now, calendar: calendar, runEfforts: efforts)
        return ProfileSummary(
            firstName: profile?.firstName,
            sessionsTotal: counted.count,
            firstSession: counted.map(\.startedAt).min(),
            streakWeeks: WeekStreak.summary(sessions: sessions, target: target, historyStart: historyStart, now: now,
                                            calendar: calendar, breaks: profile?.trainingBreaks ?? []).streak,
            morningScore: recovery?.score,
            morningScoreIsEstimated: recovery?.isEstimated ?? false,
            wallLifts: RecordStats.wall(recordStats.strength, sessions: sessions),
            runs: recordStats.runs,
            badges: Badges.make(sessions: sessions, target: target, historyStart: historyStart, now: now, calendar: calendar,
                                breaks: profile?.trainingBreaks ?? []))
    }

    /// The profile's active program, like `StatsService`.
    private func activeProgram(of profile: UserProfile?) async throws -> Program? {
        guard let id = profile?.activeProgramID else { return nil }
        return try await programs.program(id: id)
    }
}
