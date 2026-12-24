import Foundation
import PulseContent
import PulseDomain

/// The six Stats views of a period, built from a single read of the repositories.
public struct StatsSnapshot: Sendable, Equatable {
    public var period: StatsPeriod
    public var load: LoadStats
    public var biometry: BiometryStats
    public var muscles: MuscleStats
    public var attendance: AttendanceStats
    public var sessions: SessionStats
    public var records: RecordStats

    public init(period: StatsPeriod, load: LoadStats, biometry: BiometryStats, muscles: MuscleStats, attendance: AttendanceStats,
                sessions: SessionStats, records: RecordStats) {
        self.period = period
        self.load = load
        self.biometry = biometry
        self.muscles = muscles
        self.attendance = attendance
        self.sessions = sessions
        self.records = records
    }
}

/// Reads the repositories once (sessions of the whole history, scores since the previous period, records, custom exercises),
/// then hands the computation to the pure functions of `Stats` (spec M7 §4 and §11). Nothing is stored: a corrected or imported
/// session shows up again at the next `snapshot`.
public struct StatsService: Sendable {
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let workouts: any WorkoutRepository
    let recoveries: any RecoveryRepository
    let records: any PersonalRecordRepository
    let userExercises: any UserExerciseRepository
    let library: ContentLibrary
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// The best segments of the Pulse runs, computed during the day's run; without a cache, the records stay at the mean pace.
    let runEfforts: (any RunBestEffortStore)?
    /// The other Apple Health workouts, counted in the load ratio; without them, only the sessions count.
    let activities: HealthActivities?
    /// The per-exercise settings: an RPE turned off on the detail screen is hidden from the mean RPE. Without them, all RPEs count.
    let exerciseSettings: (any ExerciseSettingsRepository)?

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, workouts: any WorkoutRepository,
                recoveries: any RecoveryRepository, records: any PersonalRecordRepository, userExercises: any UserExerciseRepository,
                library: ContentLibrary, calendar: Calendar, now: @escaping @Sendable () -> Date,
                runEfforts: (any RunBestEffortStore)? = nil, activities: HealthActivities? = nil,
                exerciseSettings: (any ExerciseSettingsRepository)? = nil) {
        self.runEfforts = runEfforts
        self.activities = activities
        self.exerciseSettings = exerciseSettings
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

    public func snapshot(for period: StatsPeriod) async throws -> StatsSnapshot {
        let now = now()
        let end = period.interval(now: now, calendar: calendar).end
        let profile = try await profiles.load()
        let program = try await activeProgram(of: profile)
        // All the sessions: the best set goes back to the whole history.
        let sessions = try await workouts.sessions(from: .distantPast, to: end)
        // The scores of the period and of the one before, for the tile comparisons.
        let previousStart = period.previousInterval(now: now, calendar: calendar).start
        let scores = try await recoveries.dailyRecoveries(from: previousStart, to: end)
        let personalRecords = try await records.records(for: nil)
        // Archived exercises stay known: an old session can still name them.
        let directory = ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))

        // Hiding is not essential: unreadable settings let the screen display, with all RPEs counted.
        let rpeHidden = ((try? await exerciseSettings?.all()) ?? []).rpeDisabledExercises
        let efforts = await runEfforts?.all() ?? [:]
        let extraLoad = await activities?.loadSessions(from: .distantPast, to: end, excluding: sessions) ?? []
        let activityStarts = await activities?.starts(from: .distantPast, to: end) ?? []
        let onboardingCompletedAt = profile?.onboardingCompletedAt
        let historyStart = ([onboardingCompletedAt] + [sessions.map(\.startedAt).min()]).compactMap { $0 }.min()
        let target = WeekStreak.target(program: program, profile: profile)
        var deloadUntil: Date?
        switch Deload.status(profile: profile, block: program?.block, now: now, calendar: calendar) {
        case .active(_, let until), .planned(_, let until): deloadUntil = until
        case .none, .declined: break
        }

        return StatsSnapshot(
            period: period,
            load: LoadStats.make(sessions: sessions, extra: extraLoad, onboardingCompletedAt: onboardingCompletedAt,
                                 deloadUntil: deloadUntil, period: period, now: now, calendar: calendar),
            biometry: BiometryStats.make(recoveries: scores, period: period, now: now, calendar: calendar),
            muscles: MuscleStats.make(sessions: sessions, directory: directory, historyStart: historyStart, period: period,
                                   now: now, calendar: calendar),
            attendance: AttendanceStats.make(sessions: sessions, activities: activityStarts, target: target,
                                             historyStart: historyStart, period: period, now: now, calendar: calendar,
                                             breaks: profile?.trainingBreaks ?? []),
            sessions: SessionStats.make(sessions: sessions, directory: directory, period: period, now: now, calendar: calendar,
                                        rpeHidden: rpeHidden),
            records: RecordStats.make(records: personalRecords, sessions: sessions, directory: directory, period: period,
                                      now: now, calendar: calendar, runEfforts: efforts))
    }

    /// The profile's active program, like `PlanningService`.
    private func activeProgram(of profile: UserProfile?) async throws -> Program? {
        guard let id = profile?.activeProgramID else { return nil }
        return try await programs.program(id: id)
    }
}
