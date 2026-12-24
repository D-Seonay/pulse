import Foundation
import PulseContent
import PulseDomain
import PulseServices
import TrainFeature

/// Everything the onboarding needs from outside: repositories, Apple Health, notifications, content, the saved step, clock and the
/// Hevy import of the Session tab.
public struct OnboardingEnvironment: Sendable {
    public var profiles: any ProfileRepository
    public var programs: any ProgramRepository
    public var health: any HealthSampleSource
    public var nightHistory: NightHistory
    public var scores: DailyScoreService
    public var notifications: any NotificationAuthorizing
    public var library: ContentLibrary
    public var stepStore: any OnboardingStepStore
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// Remembers, in the same preferences as the step, that access to Apple Health was requested: the app only offers
    /// « Connecter Apple Santé » to those who passed this step. In memory by default (tests, previews).
    public var once: any OnceLog
    /// The Session tab, for the optional Hevy import on the last screen; `nil`: the screen does not offer it.
    public var train: TrainEnvironment?
    /// The measurement system of the region: it gives the weight unit of the draft (pounds in the United States) and the height
    /// input (feet and inches where distances are in miles). The iPhone's by default.
    public var measurementSystem: Locale.MeasurementSystem
    /// Anonymous usage statistics: the steps reached, the Apple Health answer and the end of the onboarding
    /// (docs/analytics.md). None by default (tests, previews).
    public var analytics: any AnalyticsTracking

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, health: any HealthSampleSource,
                nightHistory: NightHistory, scores: DailyScoreService, notifications: any NotificationAuthorizing,
                library: ContentLibrary, stepStore: any OnboardingStepStore, calendar: Calendar,
                now: @escaping @Sendable () -> Date, once: any OnceLog = InMemoryOnceLog(), train: TrainEnvironment? = nil,
                measurementSystem: Locale.MeasurementSystem = Locale.autoupdatingCurrent.measurementSystem,
                analytics: any AnalyticsTracking = NoAnalytics()) {
        self.profiles = profiles
        self.programs = programs
        self.health = health
        self.nightHistory = nightHistory
        self.scores = scores
        self.notifications = notifications
        self.library = library
        self.stepStore = stepStore
        self.calendar = calendar
        self.now = now
        self.once = once
        self.train = train
        self.measurementSystem = measurementSystem
        self.analytics = analytics
    }
}
