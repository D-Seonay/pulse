import Foundation
import LiveSessionFeature
import OnboardingFeature
import PlanningFeature
import PulseContent
import PulseDomain
import PulseHealth
import PulsePersistence
import PulseServices
import SupplementsFeature
import SwiftData
import TodayFeature
import TrainFeature
import WidgetFeature

/// The app's external dependencies, assembled once at launch.
struct AppDependencies: Sendable {
    #if DEBUG
    /// Preferences of the memory mode (`-PulseStore inMemory`), emptied at each launch.
    static let memoryDefaultsSuite = "fr.seonay.pulse.memory"
    /// Preferences of the disk mode (`-PulseStore disk`), kept between launches and emptied with `-PulseResetStore YES`.
    static let diskDefaultsSuite = "fr.seonay.pulse.disk"
    #endif
    /// Preferences of the app target tests, never those of the real app.
    static let testingDefaultsSuite = "fr.seonay.pulse.tests"

    let health: any HealthReading
    let healthSource: any HealthSampleSource
    let notifications: any NotificationAuthorizing
    /// The authorization the live session screen asks for; the UI tests' one is granted, so that the « notifications désactivées »
    /// notice does not cover the screen.
    let liveSessionNotifications: any NotificationAuthorizing
    /// The check-in reminder for those without a watch: rescheduled with the other reminders and after a check-in.
    let checkInReminders: CheckInReminderService
    /// The week review reminder, on Sunday evening: rescheduled with the other reminders and when its setting changes.
    let weekReviewReminders: WeekReviewReminders
    let onboardingSteps: any OnboardingStepStore
    let now: @Sendable () -> Date
    let launch: LaunchOptions
    let calendar: Calendar
    let content: ContentLibrary
    let container: ModelContainer
    let storeMode: StoreMode
    let storeError: StoreFailure?
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let userExercises: any UserExerciseRepository
    /// The workouts without the watch's runs already covered by a Pulse run: all screens and services read it, except `WorkoutHistory`,
    /// which keeps the raw repository to align imported sessions (spec V2a §5.3).
    let workouts: any WorkoutRepository
    let scheduledDays: any ScheduledDayRepository
    /// The only path to the dated week: the Planning tab, its moves, the streak and the month.
    let planning: PlanningService
    let recovery: any RecoveryRepository
    /// The only daily score service: onboarding and Today share it, its writes go through a single queue.
    let scores: DailyScoreService
    let supplements: any SupplementRepository
    /// The only path to supplements: the screen, the Today and recap cards, and the « Pris » action of the reminders.
    let supplementService: SupplementService
    /// The only write point for profile settings (spec M7 §15): it reschedules the supplement reminders and the bedtime ones
    /// when their settings change.
    let settings: SettingsService
    /// The bedtime reminders, rescheduled at the same moments as the supplement reminders and when the sleep settings change.
    let bedtimeReminderService: BedtimeReminderService
    let bodyMeasurements: any BodyMeasurementRepository
    let personalRecords: any PersonalRecordRepository
    let exerciseSettings: any ExerciseSettingsRepository
    /// The only records recompute: the Hevy import and the history screens share it, its recomputes go through a single queue.
    let records: RecordsService
    let recordsRepair: RecordsRepair
    /// What each iCloud import touched, read from the persistent history starting at the token kept in the preferences (#275).
    let cloudImports: CloudImportHistory
    /// The kept Hevy mappings, in the preferences suite that full deletion empties.
    let hevyMappings: UserDefaultsHevyMappingStore
    let hevyImporter: HevyImporter
    let healthCache: any HealthSampleCache
    /// Last opening and last announced day, in the preferences suite that full deletion empties.
    let activity: any DayActivityLog
    /// What is done only once per device (the « notifications désactivées » notice, the Apple Health access request).
    let once: any OnceLog
    /// The dismissed catch-up questions on Today (« Garder »), in the same preferences suite as `once`.
    let catchUpDismissals: any CatchUpDismissals
    /// The end-of-block recaps dismissed on Today (« Plus tard », #247), in the same preferences suite.
    let blockReviewDismissals: any BlockReviewDismissals
    /// The only run that reads Apple Health and updates the day's score, in the foreground as in the background.
    let refresher: DayRefresher
    let cycle: CycleTracking? // « Tenir compte de mon cycle » (#243) : passage du jour et Paramètres ; `nil` sans Apple Santé.
    /// The Apple Health wake-ups; `nil` without Apple Health, with a launch scenario and in memory mode.
    let backgroundDelivery: HealthKitBackgroundDelivery?
    let activeSession: any ActiveSessionStore
    /// The only path to the session in progress: Today, the Session tab, the live session screen and the Live Activity buttons.
    let liveSession: ActiveSessionService
    /// The session's Live Activity; the root ends, at launch, those that no longer match the session in progress.
    let sessionActivity: any SessionActivityControlling
    /// « Son de fin de repos » and « Bips 3-2-1 »: the session screen reads them, the settings write them.
    let restSounds: any RestSoundPreferencesStore
    /// The run: its only service, its tracks, its settings and its HealthKit workout.
    let run: RunDependencies
    /// The mixed day (Hyrox style): its only service and its HealthKit workout.
    let mixed: MixedDependencies
    /// Session and body photos, with the lock and the authentication of body photos.
    let photos: PhotoDependencies
    /// The only path to the pains in progress during the year (#245): Today, Profile, the day's session and the live session.
    let pains: PainService
    let inspector: any StoreInspector
    /// The last successful iCloud sync and the last error; nothing to report outside iCloud mode.
    let cloudSync: any CloudSyncMonitoring
    let exporter: any DataExporter
    let eraser: any DataEraser
    let seeder: SampleDataSeeder
    /// The notification authorization in iOS settings; always granted in memory mode and in tests.
    let notificationStatus: @Sendable () async -> NotificationAuthorizationStatus
    /// Anonymous usage statistics (docs/analytics.md): Umami in Release, nothing in Debug and in tests.
    let analytics: AnalyticsDependencies

    /// What changes between the real app, the memory mode of the UI tests and the app target tests. The extensions in the other
    /// files (daily refresh, run) read it.
    struct Wiring {
        var health: any HealthReading
        var healthSource: any HealthSampleSource
        var notifications: any NotificationAuthorizing
        var liveSessionNotifications: any NotificationAuthorizing
        var healthEraser: any HealthErasing
        /// Writes sessions to Apple Health; `nil` without Apple Health, with a launch scenario, in memory mode and in tests.
        var healthWriter: (any WorkoutHealthWriting)?
        /// The real app's app group; a fake in memory mode and in tests.
        var widgets: any WidgetPublishing
        /// The morning notification; a fake in memory mode and in tests.
        var morningScore: any NotificationScheduling
        /// The rest end notification; a fake in memory mode and in tests.
        var restNotifier: any RestTimerNotifying
        /// The supplement reminders; a fake in memory mode and in tests.
        var supplementReminders: any SupplementReminderScheduling
        /// The bedtime reminders; a fake in memory mode and in tests.
        var bedtimeReminders: any BedtimeReminderScheduling
        /// The reminder to take body photos again; a fake in memory mode and in tests.
        var bodyPhotoReminders: any BodyPhotoReminderScheduling
        /// Writes intakes to Apple Health; `nil` in the same cases as `healthWriter`.
        var supplementHealth: (any SupplementHealthWriting)?
        /// The session's Live Activity; a fake in memory mode and in tests.
        var sessionActivity: any SessionActivityControlling
        /// The run: HealthKit workout, location, voice, Live Activity and forgotten-run reminder; fakes in memory mode and in tests.
        var run: RunAdapters
        /// The real app's body photos folder; in memory in the UI test modes and in tests.
        var bodyPhotos: any BodyPhotoStore
        /// `nil`: full deletion has no notification to remove.
        var notificationCanceling: (any NotificationCanceling)?
        var backgroundDelivery: HealthKitBackgroundDelivery?
        /// `nil`: the SwiftData store inspector.
        var inspector: (any StoreInspector)?
        /// The notification state in iOS settings; « autorisées » in memory mode and in tests.
        var notificationStatus: @Sendable () async -> NotificationAuthorizationStatus
        /// `nil` : `UserDefaults.standard`.
        var defaultsSuite: String?
        var calendar: Calendar
        var now: @Sendable () -> Date
        var launch: LaunchOptions
        /// Replaced by sync tracking when the store goes to iCloud.
        var cloudSync: any CloudSyncMonitoring = NoCloudSync()
        /// Anonymous usage statistics; none in the UI test modes and in tests.
        var analytics: any AnalyticsTracking = NoAnalytics()
    }

    /// Real Apple Health when the device allows it; iCloud on device, local file on simulator, memory as a last resort.
    /// In Debug, launch options replace the store, Apple Health and the clock.
    static func live() -> AppDependencies {
        #if DEBUG
        let launch = LaunchOptions.parse(ProcessInfo.processInfo.arguments)
        #else
        let launch = LaunchOptions()
        #endif
        // Follows the iPhone's time zone: after a trip, « aujourd'hui » and civil days are those of the new time zone.
        let calendar = Calendar.autoupdatingCurrent
        let fixedNow = launch.fixedNow
        let now: @Sendable () -> Date = { fixedNow ?? Date.now }
        let reader = HealthKitReader.isAvailable ? HealthKitReader() : nil
        let healthSource: any HealthSampleSource
        if let scenario = launch.healthScenario {
            healthSource = ScenarioHealthSource(scenario: scenario, now: now(), calendar: calendar)
        } else if let reader {
            healthSource = reader
        } else {
            healthSource = UnavailableHealthSource()
        }
        let scheduler = UserNotificationScheduler(now: now)
        let authorizer = UserNotificationAuthorizer(analytics: AppAnalytics.liveTracker())
        let writer = reader != nil && launch.healthScenario == nil ? HealthKitWorkoutWriter() : nil
        var wiring = Wiring(health: reader ?? StubHealthReader(), healthSource: healthSource,
                            notifications: authorizer, liveSessionNotifications: authorizer,
                            healthEraser: writer ?? StubHealthEraser(), healthWriter: writer,
                            widgets: AppGroupWidgetPublisher(file: WidgetSnapshotFile.appGroup()),
                            morningScore: scheduler, restNotifier: scheduler, supplementReminders: scheduler, bedtimeReminders: scheduler,
                            bodyPhotoReminders: scheduler, supplementHealth: writer, sessionActivity: SessionActivityController(),
                            run: .live(healthSession: writer != nil ? HealthKitRunRecorder() : nil, reminders: scheduler),
                            bodyPhotos: FileBodyPhotoStore(directory: bodyPhotosDirectory), notificationCanceling: scheduler,
                            backgroundDelivery: launch.healthScenario == nil ? reader.map(HealthKitBackgroundDelivery.init) : nil,
                            inspector: nil, notificationStatus: { await UserNotificationAuthorizer.status() },
                            defaultsSuite: nil, calendar: calendar, now: now, launch: launch, analytics: authorizer.analytics)
        #if DEBUG
        if let tested = launchStore(&wiring) { return tested }
        #endif
        #if targetEnvironment(simulator)
        let preferred = StoreMode.localOnly
        #else
        let preferred = StoreMode.cloud
        #endif
        do {
            return try make(wiring, mode: preferred, error: nil)
        } catch {
            let failure = storeFailure(logging: error)
            guard let fallback = try? make(wiring, mode: .inMemory, error: failure) else { crash(error) }
            return fallback
        }
    }

    /// In-memory container, fakes and a dedicated preferences suite, for tests and previews.
    static func testing(health: any HealthReading = StubHealthReader(), healthSource: (any HealthSampleSource)? = nil,
                        healthEraser: any HealthErasing = StubHealthEraser(), calendar: Calendar = .current,
                        inspector: (any StoreInspector)? = nil, storeError: StoreFailure? = nil) -> AppDependencies {
        let now: @Sendable () -> Date = { Date.now }
        let wiring = Wiring(
            health: health,
            healthSource: healthSource ?? ScenarioHealthSource(scenario: .noData, now: now(), calendar: calendar),
            notifications: StubNotificationAuthorizer(granted: false),
            liveSessionNotifications: StubNotificationAuthorizer(granted: false), healthEraser: healthEraser, healthWriter: nil,
            widgets: StubWidgetPublisher(), morningScore: StubNotificationScheduler(), restNotifier: StubRestTimerNotifier(),
            supplementReminders: StubSupplementReminderScheduler(), bedtimeReminders: StubBedtimeReminderScheduler(),
            bodyPhotoReminders: StubBodyPhotoReminderScheduler(), supplementHealth: nil,
            sessionActivity: StubSessionActivityController(), run: .stubs, bodyPhotos: InMemoryBodyPhotoStore(),
            notificationCanceling: nil, backgroundDelivery: nil, inspector: inspector, notificationStatus: { .authorized },
            defaultsSuite: testingDefaultsSuite, calendar: calendar, now: now, launch: LaunchOptions())
        guard let dependencies = try? make(wiring, mode: .inMemory, error: storeError) else { crash(nil) }
        return dependencies
    }

    /// The iCloud sync tracking starts before the store opens, to see its setup.
    private static func make(_ wiring: Wiring, mode: StoreMode, error: StoreFailure?) throws -> AppDependencies {
        var wiring = wiring
        if mode == .cloud { wiring.cloudSync = CloudKitSyncMonitor(suiteName: wiring.defaultsSuite) }
        return try make(wiring, container: PersistenceStack.makeContainer(mode: mode), mode: mode, error: error)
    }

    // swiftlint:disable:next function_body_length
    private static func make(_ wiring: Wiring, container: ModelContainer, mode: StoreMode,
                             error: StoreFailure?) throws -> AppDependencies {
        let content = ContentLibrary.bundled
        let calendar = wiring.calendar
        let recovery = SwiftDataRecoveryRepository(modelContainer: container, calendar: calendar)
        let profiles = SwiftDataProfileRepository(modelContainer: container)
        let programs = SwiftDataProgramRepository(modelContainer: container)
        let scores = DailyScoreService(recovery: recovery, calendar: calendar)
        let healthCache = SwiftDataHealthSampleCache(modelContainer: container)
        let activity = UserDefaultsDayActivityLog(suiteName: wiring.defaultsSuite)
        // Everyone reads the sessions without the watch duplicates, except `WorkoutHistory` (spec V2a §5.3).
        let storedWorkouts = SwiftDataWorkoutRepository(modelContainer: container)
        let workouts = DeduplicatingWorkoutRepository(base: storedWorkouts)
        let scheduledDays = SwiftDataScheduledDayRepository(modelContainer: container, calendar: calendar)
        let userExercises = SwiftDataUserExerciseRepository(modelContainer: container)
        let bodyMeasurements = SwiftDataBodyMeasurementRepository(modelContainer: container)
        let planning = PlanningService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduledDays,
                                       calendar: calendar, now: wiring.now, activities: HealthActivities(healthCache, profiles, calendar))
        let stores = RefresherStores(
            profiles: profiles, programs: programs, recovery: recovery, storedWorkouts: storedWorkouts, scheduledDays: scheduledDays,
            userExercises: userExercises, bodyMeasurements: bodyMeasurements, healthCache: healthCache, activity: activity,
            planning: planning, container: container, runBestEfforts: UserDefaultsRunBestEffortStore(suiteName: wiring.defaultsSuite),
            pains: makePains(wiring, container: container, content: content))
        let cycle = makeCycle(wiring)
        let refresher = makeRefresher(wiring, stores: stores, scores: scores, cycle: cycle)
        let personalRecords = SwiftDataPersonalRecordRepository(modelContainer: container)
        let records = makeRecords(wiring, workouts: workouts, records: personalRecords, userExercises: userExercises,
                                  content: content)
        let (hevyMappings, hevyImporter) = makeHevy(wiring, stores: stores, records: records, library: content)
        let activeSession = SwiftDataActiveSessionStore(modelContainer: container)
        let exerciseSettings = SwiftDataExerciseSettingsRepository(modelContainer: container)
        let (supplements, supplementService) = makeSupplements(wiring, container: container, stores: stores, workouts: workouts)
        let (settings, bedtimeReminderService) = makeSettings(wiring, stores: stores, supplementService: supplementService)
        let photos = PhotoDependencies(wiring, container: container, measurements: bodyMeasurements)
        let liveSession = ActiveSessionService(
            store: activeSession, workouts: workouts, profiles: profiles, settings: exerciseSettings, userExercises: userExercises,
            records: records, library: content, restNotifier: wiring.restNotifier, activity: wiring.sessionActivity, calendar: calendar,
            now: wiring.now, health: healthExporter(wiring, workouts, profiles, bodyMeasurements), sessionPhotos: photos.sessionRepository,
            pains: stores.pains, analytics: wiring.analytics)
        return AppDependencies(
            health: wiring.health, healthSource: wiring.healthSource, notifications: wiring.notifications,
            liveSessionNotifications: wiring.liveSessionNotifications, checkInReminders: checkIns(wiring, stores, refresher),
            weekReviewReminders: weekReviewReminders(wiring),
            onboardingSteps: UserDefaultsOnboardingStepStore(suiteName: wiring.defaultsSuite), now: wiring.now, launch: wiring.launch,
            calendar: calendar, content: content, container: container, storeMode: mode, storeError: error,
            profiles: profiles, programs: programs, userExercises: userExercises, workouts: workouts, scheduledDays: scheduledDays,
            planning: planning, recovery: recovery, scores: scores, supplements: supplements, supplementService: supplementService,
            settings: settings, bedtimeReminderService: bedtimeReminderService, bodyMeasurements: bodyMeasurements,
            personalRecords: personalRecords, exerciseSettings: exerciseSettings, records: records,
            recordsRepair: recordsRepair(wiring, records), cloudImports: cloudImports(wiring, container),
            hevyMappings: hevyMappings, hevyImporter: hevyImporter,
            healthCache: healthCache, activity: activity, once: UserDefaultsOnceLog(suiteName: wiring.defaultsSuite),
            catchUpDismissals: UserDefaultsCatchUpDismissals(suiteName: wiring.defaultsSuite),
            blockReviewDismissals: UserDefaultsBlockReviewDismissals(suiteName: wiring.defaultsSuite), refresher: refresher, cycle: cycle,
            backgroundDelivery: wiring.backgroundDelivery, activeSession: activeSession, liveSession: liveSession,
            sessionActivity: wiring.sessionActivity, restSounds: UserDefaultsRestSoundPreferencesStore(suiteName: wiring.defaultsSuite),
            run: RunDependencies(wiring, container: container, workouts: workouts, profiles: profiles, bestEfforts: stores.runBestEfforts),
            mixed: MixedDependencies(wiring, container: container, workouts: workouts, content: content),
            photos: photos, pains: stores.pains,
            inspector: wiring.inspector ?? SwiftDataStoreInspector(container: container, cloudEnabled: mode == .cloud),
            cloudSync: wiring.cloudSync, exporter: makeExporter(wiring, stores: stores, content: content),
            eraser: makeEraser(wiring, container: container, refresher: refresher),
            seeder: SampleDataSeeder(container: container, calendar: calendar), notificationStatus: wiring.notificationStatus,
            analytics: AnalyticsDependencies(wiring))
    }

    #if DEBUG
    /// The memory mode or the disk mode of the UI tests, with the fakes; `nil` for the real app. The disk mode keeps its data
    /// and preferences from one launch to the next, except with `-PulseResetStore YES`.
    private static func launchStore(_ wiring: inout Wiring) -> AppDependencies? {
        let launch = wiring.launch
        if launch.storeInMemory {
            UserDefaults(suiteName: memoryDefaultsSuite)?.removePersistentDomain(forName: memoryDefaultsSuite)
            wiring.useMemoryDoubles(defaultsSuite: memoryDefaultsSuite)
            guard let memory = try? make(wiring, mode: .inMemory, error: nil) else { crash(nil) }
            return memory
        }
        guard launch.storeOnDisk else { return nil }
        let directory = FileManager.default.temporaryDirectory.appending(path: "PulseUITestStore", directoryHint: .isDirectory)
        if launch.resetsStore {
            UserDefaults(suiteName: diskDefaultsSuite)?.removePersistentDomain(forName: diskDefaultsSuite)
            try? FileManager.default.removeItem(at: directory)
        }
        wiring.useMemoryDoubles(defaultsSuite: diskDefaultsSuite)
        // The disk mode's body photos live with its store, and are erased with it.
        wiring.bodyPhotos = FileBodyPhotoStore(directory: directory.appending(path: "BodyPhotos", directoryHint: .isDirectory))
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return try make(wiring, container: PersistenceStack.makeContainer(directory: directory), mode: .localOnly, error: nil)
        } catch {
            crash(error)
        }
    }
    #endif
}

extension AppDependencies {
    static func preview() -> AppDependencies {
        testing()
    }
}

// MARK: - Data

extension AppDependencies {
    /// The JSON and CSV exports, with the app version and the content version. The fall-asleep and wake-up times of the nights on the
    /// Night screen are reread from the local cache at each export, never stored (M8 boundary).
    private static func makeExporter(_ wiring: Wiring, stores: RefresherStores, content: ContentLibrary) -> any DataExporter {
        let nights = NightDetailService(cache: stores.healthCache, calendar: wiring.calendar, now: wiring.now)
        return SwiftDataExporter(container: stores.container, appVersion: appVersion, contentVersion: content.contentVersion,
                                 exerciseNames: { content.exercise(id: $0)?.name.localized },
                                 nights: { await nights.nights().map(\.night) })
    }

    /// The kept Hevy mappings, in the preferences suite that full deletion empties, and the import that reads them: it writes the
    /// sessions without the watch duplicates and recomputes the records through the only records service.
    private static func makeHevy(_ wiring: Wiring, stores: RefresherStores, records: RecordsService,
                                 library: ContentLibrary) -> (UserDefaultsHevyMappingStore, HevyImporter) {
        let mappings = UserDefaultsHevyMappingStore(suiteName: wiring.defaultsSuite)
        let importer = HevyImporter(workouts: DeduplicatingWorkoutRepository(base: stores.storedWorkouts),
                                    userExercises: stores.userExercises, records: records, mappings: mappings, library: library,
                                    calendar: wiring.calendar, now: wiring.now, analytics: wiring.analytics)
        return (mappings, importer)
    }

    /// Erases the store, body photos and their export, preferences, notifications, the widget snapshot, the exports, the GPX file
    /// to share and the diagnostic reports. It waits for a refresh in progress to finish, which would republish the erased snapshot.
    /// The body photos repository is the wiring's, which their service also reads: never a second one on the same folder.
    private static func makeEraser(_ wiring: Wiring, container: ModelContainer, refresher: DayRefresher) -> any DataEraser {
        let store = SwiftDataEraser(container: container, defaultsSuite: wiring.defaultsSuite,
                                    defaultsDomain: wiring.defaultsSuite ?? Bundle.main.bundleIdentifier ?? "fr.seonay.pulse",
                                    healthEraser: wiring.healthEraser, notifications: wiring.notificationCanceling,
                                    widgets: wiring.widgets, exportsDirectory: SwiftDataExporter.exportsDirectory,
                                    bodyPhotos: wiring.bodyPhotos, bodyPhotoExportDirectory: BodyPhotoService.exportDirectory,
                                    runGPXDirectory: RunGPXFile.directory)
        return DiagnosticReportsEraser(inner: SerializedDataEraser(refresher: refresher, inner: store), reports: diagnosticReports)
    }
}
