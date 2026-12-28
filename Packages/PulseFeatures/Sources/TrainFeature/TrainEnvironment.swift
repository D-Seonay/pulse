import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// Everything the « Séance » tab needs from outside: the profile and its program, the saved scores, the sessions, the
/// exercises and their settings, the records, the Hevy import, the content, the session in progress and the clock.
public struct TrainEnvironment: Sendable {
    public var profiles: any ProfileRepository
    public var programs: any ProgramRepository
    public var recovery: any RecoveryRepository
    public var workouts: any WorkoutRepository
    public var userExercises: any UserExerciseRepository
    public var exerciseSettings: any ExerciseSettingsRepository
    public var personalRecords: any PersonalRecordRepository
    public var records: RecordsService
    public var importer: HevyImporter
    public var library: ContentLibrary
    public var activeSession: ActiveSessionService
    /// The dated week: its moves change the day's session (spec M6 §4); `nil`: the template week alone.
    public var scheduledDays: (any ScheduledDayRepository)?
    /// The session photos; `nil`: no Photos section (previews, tests, sessions without photos).
    public var sessionPhotos: SessionPhotoService?
    /// The cache of the best run segments, where the target pace of a run started from recent outings comes from;
    /// `nil`: only whole outings count.
    public var runEfforts: (any RunBestEffortStore)?
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// Called after a write that other tabs display: a deleted or corrected session, a Hevy import, a custom exercise's load
    /// type changed. The app root then rereads its tabs (#207); nothing by default.
    public var onDataChanged: DataChangeHandler
    /// Current pains over the year (#245): the day's session started from here drops, like Today, the exercises that work a
    /// painful area. `nil`: the day's session as planned.
    public var pains: PainService?
    /// Anonymous usage statistics: a program shared, a program link opened, a received program saved (docs/analytics.md).
    /// None by default (tests, previews).
    public var analytics: any AnalyticsTracking

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, recovery: any RecoveryRepository,
                workouts: any WorkoutRepository, userExercises: any UserExerciseRepository,
                exerciseSettings: any ExerciseSettingsRepository, personalRecords: any PersonalRecordRepository,
                records: RecordsService, importer: HevyImporter, library: ContentLibrary,
                activeSession: ActiveSessionService, scheduledDays: (any ScheduledDayRepository)? = nil, calendar: Calendar,
                now: @escaping @Sendable () -> Date, sessionPhotos: SessionPhotoService? = nil,
                runEfforts: (any RunBestEffortStore)? = nil, onDataChanged: @escaping DataChangeHandler = {},
                pains: PainService? = nil, analytics: any AnalyticsTracking = NoAnalytics()) {
        self.profiles = profiles
        self.programs = programs
        self.recovery = recovery
        self.workouts = workouts
        self.userExercises = userExercises
        self.exerciseSettings = exerciseSettings
        self.personalRecords = personalRecords
        self.records = records
        self.importer = importer
        self.library = library
        self.activeSession = activeSession
        self.scheduledDays = scheduledDays
        self.sessionPhotos = sessionPhotos
        self.runEfforts = runEfforts
        self.calendar = calendar
        self.now = now
        self.onDataChanged = onDataChanged
        self.pains = pains
        self.analytics = analytics
    }
}
