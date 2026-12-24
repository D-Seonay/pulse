import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// Everything Today needs from the outside: the daily refresher (profile, program, nights, score), the saved sessions,
/// the user's exercises and settings, the session in progress, the journal, the content and the clock.
public struct TodayEnvironment: Sendable {
    public var refresher: DayRefresher
    public var workouts: any WorkoutRepository
    public var userExercises: any UserExerciseRepository
    public var exerciseSettings: any ExerciseSettingsRepository
    public var activeSession: ActiveSessionService
    public var library: ContentLibrary
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// The nights of the cache, for the Night screen opened from the Sleep tile.
    public var nights: NightDetailService
    /// The request for Apple Health access, for « Connecter Apple Santé » on the check-in banner; `nil`: the banner does not
    /// offer it.
    public var healthAccess: HealthAccess?
    /// The other workouts from Apple Health, counted in the load ratio and the deload suggestion; `nil`: only the sessions
    /// count.
    public var activities: HealthActivities?
    /// The check-in reminder, rescheduled after a check-in: today's no longer fires. `nil`: no reminder.
    public var checkInReminders: CheckInReminderService?
    /// The evening journal: the « Hier soir » card and the log. `nil`: neither card nor log.
    public var journal: JournalService?
    /// Planning, which reads yesterday's session to catch up and catches it up; `nil`: no question on the card.
    public var planning: PlanningService?
    /// The catch-up questions the user dismissed (« Garder »).
    public var catchUpDismissals: any CatchUpDismissals
    /// The pains in progress during the year (#245): « J'ai une douleur » and the morning follow-up question. `nil`: neither.
    public var pains: PainService?
    /// The block recaps dismissed (« Plus tard », #247).
    public var blockReviewDismissals: any BlockReviewDismissals
    /// The cache of the best segments of runs, where the target pace of today's run comes from along with recent outings;
    /// `nil`: only whole outings count.
    public var runEfforts: (any RunBestEffortStore)?
    /// Called after a check-in or a feeling is saved: today's score changed, the app root reloads its tabs
    /// (#207); nothing by default.
    public var onDataChanged: DataChangeHandler
    /// Anonymous usage statistics: the day's score shown, "Why" opened, a check-in done (docs/analytics.md). None by default.
    public var analytics: any AnalyticsTracking

    public init(refresher: DayRefresher, workouts: any WorkoutRepository, userExercises: any UserExerciseRepository,
                exerciseSettings: any ExerciseSettingsRepository, activeSession: ActiveSessionService, library: ContentLibrary,
                calendar: Calendar, now: @escaping @Sendable () -> Date, nights: NightDetailService,
                healthAccess: HealthAccess? = nil, activities: HealthActivities? = nil,
                checkInReminders: CheckInReminderService? = nil, journal: JournalService? = nil,
                planning: PlanningService? = nil, catchUpDismissals: any CatchUpDismissals = InMemoryCatchUpDismissals(),
                pains: PainService? = nil, blockReviewDismissals: any BlockReviewDismissals = InMemoryBlockReviewDismissals(),
                runEfforts: (any RunBestEffortStore)? = nil, onDataChanged: @escaping DataChangeHandler = {},
                analytics: any AnalyticsTracking = NoAnalytics()) {
        self.refresher = refresher
        self.workouts = workouts
        self.userExercises = userExercises
        self.exerciseSettings = exerciseSettings
        self.activeSession = activeSession
        self.library = library
        self.calendar = calendar
        self.now = now
        self.nights = nights
        self.healthAccess = healthAccess
        self.activities = activities
        self.checkInReminders = checkInReminders
        self.journal = journal
        self.planning = planning
        self.catchUpDismissals = catchUpDismissals
        self.pains = pains
        self.blockReviewDismissals = blockReviewDismissals
        self.runEfforts = runEfforts
        self.onDataChanged = onDataChanged
        self.analytics = analytics
    }
}
