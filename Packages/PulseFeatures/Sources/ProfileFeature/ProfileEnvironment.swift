import Foundation
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// Everything the Profile tab needs from outside: the summary, the weigh-ins, the settings, the Apple Health state, the stored
/// data (inspection, export, deletion), what only the app knows (notification authorization, the day's run, version, privacy
/// policy), the run settings, the body photos and the clock.
public struct ProfileEnvironment: Sendable {
    public var profile: ProfileService
    public var body: BodyService
    public var settings: SettingsService
    public var healthCache: any HealthSampleCache
    public var inspector: any StoreInspector
    public var exporter: any DataExporter
    public var eraser: any DataEraser
    /// Pulse's notification authorization in the iOS settings.
    public var notificationStatus: @Sendable () async -> NotificationAuthorizationStatus
    /// Asks iOS for notification authorization; true if granted.
    public var requestNotificationAuthorization: @Sendable () async -> Bool
    /// « Relire maintenant »: starts the day's run.
    public var refreshHealth: @Sendable () async -> Void
    /// « 1.0.2 (14) ».
    public var appVersion: String
    /// Read from the Info.plist; `nil` while it is empty (spec M7 §16).
    public var privacyPolicyURL: URL?
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// The run settings, per device: for now the voice announcements at each kilometer.
    public var runPreferences: any RunPreferencesStore
    /// The body photos; `nil`: the « Photos de corps » row does not appear.
    public var bodyPhotos: BodyPhotoService?
    /// Face ID or the iPhone passcode, which locks the body photos. Without it, the « Photos de corps » row does not appear and
    /// the screen, if it were opened anyway, would stay locked.
    public var ownerAuthentication: (any DeviceOwnerAuthenticating)?
    /// The « Verrouiller avec Face ID » setting, per device.
    public var bodyPhotoLock: any BodyPhotoLockStore
    /// The reminder to take body photos again, per device; `nil`: the screen offers no reminder.
    public var bodyPhotoReminders: BodyPhotoReminders?
    /// The Session tab environment, to open a lift's progression from the records wall, like Stats → Records; `nil`: the wall's
    /// rows do not open.
    public var train: TrainEnvironment?
    /// Today's sleep plan (goal, wake-ups, advised bedtime); `nil`: the footer of the « Sommeil » section invites the user to
    /// choose a wake-up time.
    public var sleepPlan: @Sendable () async -> SleepPlan?
    /// The Apple Health access request, for « Connecter Apple Santé » in the Apple Health section; `nil`: the section does not
    /// offer it.
    public var healthAccess: HealthAccess?
    /// The check-in reminder for those without a watch, set in the notifications; `nil`: the row does not appear.
    public var checkInReminders: CheckInReminderService?
    /// The week recap reminder, on Sunday evening, set in the notifications; `nil`: the row does not appear.
    public var weekReviewReminders: WeekReviewReminders?
    /// The last successful iCloud sync and the last error, for « Mes données ».
    public var cloudSync: any CloudSyncMonitoring
    /// « Son de fin de repos » and « Bips 3-2-1 », per device: the same settings the session screen reads.
    public var restSounds: any RestSoundPreferencesStore
    /// The pains during the year (#245): the history, the corrections and « J'ai une douleur ». `nil`: the « Douleurs » row does
    /// not appear.
    public var pains: PainService?
    /// « Tenir compte de mon cycle » (#243), per device; `nil`: the row does not appear.
    public var cycle: CycleTracking?
    /// The year recap; `nil`: the « Ton année » row does not appear.
    public var yearReview: YearReviewService?
    /// Anonymous usage statistics: the Settings screens viewed (docs/analytics.md). None by default.
    public var analytics: any AnalyticsTracking
    /// "Share anonymous usage statistics", per device, on the About page of Settings.
    public var analyticsPreferences: any AnalyticsPreferencesStore

    /// The body photos are only offered with their service and their authenticator: never a screen opened without a lock.
    public var offersBodyPhotos: Bool {
        bodyPhotos != nil && ownerAuthentication != nil
    }

    public init(profile: ProfileService, body: BodyService, settings: SettingsService, healthCache: any HealthSampleCache,
                inspector: any StoreInspector, exporter: any DataExporter, eraser: any DataEraser,
                notificationStatus: @escaping @Sendable () async -> NotificationAuthorizationStatus,
                requestNotificationAuthorization: @escaping @Sendable () async -> Bool,
                refreshHealth: @escaping @Sendable () async -> Void,
                appVersion: String, privacyPolicyURL: URL?, calendar: Calendar, now: @escaping @Sendable () -> Date,
                runPreferences: any RunPreferencesStore = InMemoryRunPreferencesStore(), bodyPhotos: BodyPhotoService? = nil,
                ownerAuthentication: (any DeviceOwnerAuthenticating)? = nil,
                bodyPhotoLock: any BodyPhotoLockStore = InMemoryBodyPhotoLockStore(),
                bodyPhotoReminders: BodyPhotoReminders? = nil, train: TrainEnvironment? = nil,
                sleepPlan: @escaping @Sendable () async -> SleepPlan? = { nil }, healthAccess: HealthAccess? = nil,
                checkInReminders: CheckInReminderService? = nil, weekReviewReminders: WeekReviewReminders? = nil,
                cloudSync: any CloudSyncMonitoring = NoCloudSync(),
                restSounds: any RestSoundPreferencesStore = InMemoryRestSoundPreferencesStore(), pains: PainService? = nil,
                cycle: CycleTracking? = nil, yearReview: YearReviewService? = nil,
                analytics: any AnalyticsTracking = NoAnalytics(),
                analyticsPreferences: any AnalyticsPreferencesStore = InMemoryAnalyticsPreferencesStore()) {
        self.yearReview = yearReview
        self.analytics = analytics
        self.analyticsPreferences = analyticsPreferences
        self.profile = profile
        self.body = body
        self.settings = settings
        self.healthCache = healthCache
        self.inspector = inspector
        self.exporter = exporter
        self.eraser = eraser
        self.notificationStatus = notificationStatus
        self.requestNotificationAuthorization = requestNotificationAuthorization
        self.refreshHealth = refreshHealth
        self.appVersion = appVersion
        self.privacyPolicyURL = privacyPolicyURL
        self.calendar = calendar
        self.now = now
        self.runPreferences = runPreferences
        self.bodyPhotos = bodyPhotos
        self.ownerAuthentication = ownerAuthentication
        self.bodyPhotoLock = bodyPhotoLock
        self.bodyPhotoReminders = bodyPhotoReminders
        self.train = train
        self.sleepPlan = sleepPlan
        self.healthAccess = healthAccess
        self.checkInReminders = checkInReminders
        self.weekReviewReminders = weekReviewReminders
        self.cloudSync = cloudSync
        self.restSounds = restSounds
        self.pains = pains
        self.cycle = cycle
    }
}

/// The screens that stay in the app target (spec M7 §16): the Apple Health diagnostic, the « Données » debug screen and the
/// deletion confirmation. The Profile tab receives them rather than moving them into a package.
public struct ProfileAppScreens {
    public var healthDiagnostics: () -> AnyView
    /// `nil` in Release: the debug screen only exists in DEBUG.
    public var dataDebug: (() -> AnyView)?
    /// `onErased` runs once everything is deleted.
    public var eraseConfirmation: (_ onErased: @escaping () async -> Void) -> AnyView
    /// « Revoir les astuces » in Settings: the app puts the tips of all features back in play (issue #100). Without it, the row
    /// does not appear.
    public var reviewTips: (@MainActor () async -> Void)?

    public init(healthDiagnostics: @escaping () -> AnyView, dataDebug: (() -> AnyView)?,
                eraseConfirmation: @escaping (_ onErased: @escaping () async -> Void) -> AnyView,
                reviewTips: (@MainActor () async -> Void)? = nil) {
        self.healthDiagnostics = healthDiagnostics
        self.dataDebug = dataDebug
        self.eraseConfirmation = eraseConfirmation
        self.reviewTips = reviewTips
    }
}
