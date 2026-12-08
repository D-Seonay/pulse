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

/// Les dépendances externes de l'app, assemblées une fois au lancement.
struct AppDependencies: Sendable {
    #if DEBUG
    /// Préférences du mode mémoire (`-PulseStore inMemory`), vidées à chaque lancement.
    static let memoryDefaultsSuite = "fr.seonay.pulse.memory"
    /// Préférences du mode disque (`-PulseStore disk`), conservées entre deux lancements et vidées avec `-PulseResetStore YES`.
    static let diskDefaultsSuite = "fr.seonay.pulse.disk"
    #endif
    /// Préférences des tests de la cible app, jamais celles de l'app réelle.
    static let testingDefaultsSuite = "fr.seonay.pulse.tests"

    let health: any HealthReading
    let healthSource: any HealthSampleSource
    let notifications: any NotificationAuthorizing
    /// L'autorisation que l'écran en direct demande ; celle des tests d'interface est accordée, pour que l'avis « notifications
    /// désactivées » ne couvre pas l'écran.
    let liveSessionNotifications: any NotificationAuthorizing
    /// Le rappel de check-in pour qui n'a pas de montre : replanifié avec les autres rappels et après un check-in.
    let checkInReminders: CheckInReminderService
    let onboardingSteps: any OnboardingStepStore
    let now: @Sendable () -> Date
    let launch: LaunchOptions
    let calendar: Calendar
    let content: ContentLibrary
    let container: ModelContainer
    let storeMode: StoreMode
    let storeError: String?
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let userExercises: any UserExerciseRepository
    /// Les séances sans les courses de la montre déjà couvertes par une course Pulse : tous les écrans et services le lisent,
    /// sauf `WorkoutHistory`, qui garde le dépôt brut pour aligner les séances importées (spec V2a §5.3).
    let workouts: any WorkoutRepository
    let scheduledDays: any ScheduledDayRepository
    /// Le seul chemin vers la semaine datée : l'onglet Planning, ses déplacements, la série et le mois.
    let planning: PlanningService
    let recovery: any RecoveryRepository
    /// Le seul service du score du jour : l'onboarding et l'accueil le partagent, ses écritures passent par une même file.
    let scores: DailyScoreService
    let supplements: any SupplementRepository
    /// Le seul chemin vers les compléments : l'écran, les cartes de l'accueil et du récap, et l'action « Pris » des rappels.
    let supplementService: SupplementService
    /// Le seul point d'écriture des réglages du profil (spec M7 §15) : il replanifie les rappels de compléments et ceux du coucher
    /// quand leurs réglages changent.
    let settings: SettingsService
    /// Les rappels de coucher, replanifiés aux mêmes moments que les rappels de compléments et quand les réglages du sommeil
    /// changent.
    let bedtimeReminderService: BedtimeReminderService
    let bodyMeasurements: any BodyMeasurementRepository
    let personalRecords: any PersonalRecordRepository
    let exerciseSettings: any ExerciseSettingsRepository
    /// Le seul recalcul des records : l'import Hevy et les écrans de l'historique le partagent, ses recalculs passent par une même file.
    let records: RecordsService
    let recordsRepair: RecordsRepair
    /// Les correspondances Hevy retenues, dans la suite de préférences que la suppression totale vide.
    let hevyMappings: UserDefaultsHevyMappingStore
    let hevyImporter: HevyImporter
    let healthCache: any HealthSampleCache
    /// Dernière ouverture et dernier jour annoncé, dans la suite de préférences que la suppression totale vide.
    let activity: any DayActivityLog
    /// Ce qui ne se fait qu'une fois par appareil (l'avis « notifications désactivées », la demande d'accès à Apple Santé).
    let once: any OnceLog
    /// Les questions de rattrapage de l'accueil écartées (« Garder »), dans la même suite de préférences que `once`.
    let catchUpDismissals: any CatchUpDismissals
    /// Les bilans de fin de bloc écartés sur l'accueil (« Plus tard », #247), dans la même suite de préférences.
    let blockReviewDismissals: any BlockReviewDismissals
    /// Le seul passage qui lit Apple Santé et met le score du jour à jour, au premier plan comme en arrière-plan.
    let refresher: DayRefresher
    /// Les réveils d'Apple Santé ; `nil` sans Apple Santé, avec un scénario de lancement et en mode mémoire.
    let backgroundDelivery: HealthKitBackgroundDelivery?
    let activeSession: any ActiveSessionStore
    /// Le seul chemin vers la séance en cours : l'accueil, l'onglet Séance, l'écran en direct et les boutons de la Live Activity.
    let liveSession: ActiveSessionService
    /// La Live Activity de la séance ; la racine y ferme, au lancement, celles qui ne correspondent plus à la séance en cours.
    let sessionActivity: any SessionActivityControlling
    /// « Son de fin de repos » et « Bips 3-2-1 » : l'écran de séance les lit, les réglages les écrivent.
    let restSounds: any RestSoundPreferencesStore
    /// La course : son seul service, ses tracés, ses réglages et sa séance HealthKit.
    let run: RunDependencies
    /// Les photos de séance et de corps, avec le verrou et l'authentification des photos de corps.
    let photos: PhotoDependencies
    /// Le seul chemin vers les douleurs en cours d'année (#245) : l'accueil, le Profil, la séance du jour et la séance en direct.
    let pains: PainService
    let inspector: any StoreInspector
    /// La dernière synchronisation iCloud réussie et la dernière erreur ; rien à dire hors du mode iCloud.
    let cloudSync: any CloudSyncMonitoring
    let exporter: any DataExporter
    let eraser: any DataEraser
    let seeder: SampleDataSeeder
    /// L'autorisation des notifications dans les réglages d'iOS ; toujours accordée en mode mémoire et dans les tests.
    let notificationStatus: @Sendable () async -> NotificationAuthorizationStatus

    /// Ce qui change entre l'app réelle, le mode mémoire des tests d'interface et les tests de la cible app. Les extensions des
    /// autres fichiers (passage du jour, course) le lisent.
    struct Wiring {
        var health: any HealthReading
        var healthSource: any HealthSampleSource
        var notifications: any NotificationAuthorizing
        var liveSessionNotifications: any NotificationAuthorizing
        var healthEraser: any HealthErasing
        /// L'écriture des séances dans Apple Santé ; `nil` sans Apple Santé, avec un scénario de lancement, en mode mémoire et
        /// dans les tests.
        var healthWriter: (any WorkoutHealthWriting)?
        /// Le groupe d'apps de l'app réelle ; une doublure en mode mémoire et dans les tests.
        var widgets: any WidgetPublishing
        /// La notification du matin ; une doublure en mode mémoire et dans les tests.
        var morningScore: any NotificationScheduling
        /// La notification de fin de repos ; une doublure en mode mémoire et dans les tests.
        var restNotifier: any RestTimerNotifying
        /// Les rappels de compléments ; une doublure en mode mémoire et dans les tests.
        var supplementReminders: any SupplementReminderScheduling
        /// Les rappels de coucher ; une doublure en mode mémoire et dans les tests.
        var bedtimeReminders: any BedtimeReminderScheduling
        /// Le rappel de reprendre des photos de corps ; une doublure en mode mémoire et dans les tests.
        var bodyPhotoReminders: any BodyPhotoReminderScheduling
        /// L'écriture des prises dans Apple Santé ; `nil` dans les mêmes cas que `healthWriter`.
        var supplementHealth: (any SupplementHealthWriting)?
        /// La Live Activity de la séance ; une doublure en mode mémoire et dans les tests.
        var sessionActivity: any SessionActivityControlling
        /// La course : séance HealthKit, localisation, voix, Live Activity et rappel d'oubli ; des doublures en mode mémoire et
        /// dans les tests.
        var run: RunAdapters
        /// Le dossier des photos de corps de l'app réelle ; en mémoire dans les modes des tests d'interface et dans les tests.
        var bodyPhotos: any BodyPhotoStore
        /// `nil` : la suppression totale n'a aucune notification à retirer.
        var notificationCanceling: (any NotificationCanceling)?
        var backgroundDelivery: HealthKitBackgroundDelivery?
        /// `nil` : l'inspecteur du magasin SwiftData.
        var inspector: (any StoreInspector)?
        /// L'état des notifications dans les réglages d'iOS ; « autorisées » en mode mémoire et dans les tests.
        var notificationStatus: @Sendable () async -> NotificationAuthorizationStatus
        /// `nil` : `UserDefaults.standard`.
        var defaultsSuite: String?
        var calendar: Calendar
        var now: @Sendable () -> Date
        var launch: LaunchOptions
        /// Remplacé par le suivi des synchronisations quand le magasin va dans iCloud.
        var cloudSync: any CloudSyncMonitoring = NoCloudSync()
    }

    /// Apple Santé réel quand l'appareil le permet ; iCloud sur appareil, fichier local sur simulateur, mémoire en dernier recours.
    /// En Debug, les options de lancement remplacent le magasin, Apple Santé et l'horloge.
    static func live() -> AppDependencies {
        #if DEBUG
        let launch = LaunchOptions.parse(ProcessInfo.processInfo.arguments)
        #else
        let launch = LaunchOptions()
        #endif
        // Suit le fuseau de l'iPhone : après un voyage, « aujourd'hui » et les jours civils sont ceux du nouveau fuseau.
        let calendar = Calendar.autoupdatingCurrent
        let now: @Sendable () -> Date
        if let fixed = launch.fixedNow {
            now = { fixed }
        } else {
            now = { Date.now }
        }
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
        let authorizer = UserNotificationAuthorizer()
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
                            defaultsSuite: nil, calendar: calendar, now: now, launch: launch)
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
            let message = storeFailureMessage(logging: error)
            guard let fallback = try? make(wiring, mode: .inMemory, error: message) else { crash(error) }
            return fallback
        }
    }

    static func preview() -> AppDependencies {
        testing()
    }

    /// Conteneur en mémoire, doublures et suite de préférences dédiée, pour les tests et les aperçus.
    static func testing(health: any HealthReading = StubHealthReader(), healthSource: (any HealthSampleSource)? = nil,
                        healthEraser: any HealthErasing = StubHealthEraser(), calendar: Calendar = .current,
                        inspector: (any StoreInspector)? = nil, storeError: String? = nil) -> AppDependencies {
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

    /// Le suivi des synchronisations iCloud commence avant l'ouverture du magasin, pour voir sa mise en place.
    private static func make(_ wiring: Wiring, mode: StoreMode, error: String?) throws -> AppDependencies {
        var wiring = wiring
        if mode == .cloud { wiring.cloudSync = CloudKitSyncMonitor(suiteName: wiring.defaultsSuite) }
        return try make(wiring, container: PersistenceStack.makeContainer(mode: mode), mode: mode, error: error)
    }

    // swiftlint:disable:next function_body_length
    private static func make(_ wiring: Wiring, container: ModelContainer, mode: StoreMode,
                             error: String?) throws -> AppDependencies {
        let content = ContentLibrary.bundled
        let calendar = wiring.calendar
        let recovery = SwiftDataRecoveryRepository(modelContainer: container, calendar: calendar)
        let profiles = SwiftDataProfileRepository(modelContainer: container)
        let programs = SwiftDataProgramRepository(modelContainer: container)
        let scores = DailyScoreService(recovery: recovery, calendar: calendar)
        let healthCache = SwiftDataHealthSampleCache(modelContainer: container)
        let activity = UserDefaultsDayActivityLog(suiteName: wiring.defaultsSuite)
        // Tout le monde lit les séances sans les doublons de la montre, sauf `WorkoutHistory` (spec V2a §5.3).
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
        let refresher = makeRefresher(wiring, stores: stores, scores: scores)
        let personalRecords = SwiftDataPersonalRecordRepository(modelContainer: container)
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises,
                                     library: content, now: wiring.now)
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
            pains: stores.pains)
        return AppDependencies(
            health: wiring.health, healthSource: wiring.healthSource, notifications: wiring.notifications,
            liveSessionNotifications: wiring.liveSessionNotifications, checkInReminders: checkIns(wiring, stores, refresher),
            onboardingSteps: UserDefaultsOnboardingStepStore(suiteName: wiring.defaultsSuite), now: wiring.now, launch: wiring.launch,
            calendar: calendar, content: content, container: container, storeMode: mode, storeError: error,
            profiles: profiles, programs: programs, userExercises: userExercises, workouts: workouts, scheduledDays: scheduledDays,
            planning: planning, recovery: recovery, scores: scores, supplements: supplements, supplementService: supplementService,
            settings: settings, bedtimeReminderService: bedtimeReminderService, bodyMeasurements: bodyMeasurements,
            personalRecords: personalRecords, exerciseSettings: exerciseSettings, records: records,
            recordsRepair: recordsRepair(wiring, records), hevyMappings: hevyMappings,
            hevyImporter: hevyImporter, healthCache: healthCache, activity: activity,
            once: UserDefaultsOnceLog(suiteName: wiring.defaultsSuite),
            catchUpDismissals: UserDefaultsCatchUpDismissals(suiteName: wiring.defaultsSuite),
            blockReviewDismissals: UserDefaultsBlockReviewDismissals(suiteName: wiring.defaultsSuite), refresher: refresher,
            backgroundDelivery: wiring.backgroundDelivery, activeSession: activeSession, liveSession: liveSession,
            sessionActivity: wiring.sessionActivity, restSounds: UserDefaultsRestSoundPreferencesStore(suiteName: wiring.defaultsSuite),
            run: RunDependencies(wiring, container: container, workouts: workouts, profiles: profiles, bestEfforts: stores.runBestEfforts),
            photos: photos, pains: stores.pains,
            inspector: wiring.inspector ?? SwiftDataStoreInspector(container: container, cloudEnabled: mode == .cloud),
            cloudSync: wiring.cloudSync, exporter: makeExporter(container: container, content: content),
            eraser: makeEraser(wiring, container: container, refresher: refresher),
            seeder: SampleDataSeeder(container: container, calendar: calendar), notificationStatus: wiring.notificationStatus)
    }

    #if DEBUG
    /// Le mode mémoire ou le mode disque des tests d'interface, avec les doublures ; `nil` pour l'app réelle. Le mode disque
    /// garde ses données et ses préférences d'un lancement à l'autre, sauf avec `-PulseResetStore YES`.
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
        // Les photos de corps du mode disque vivent avec son magasin, et s'effacent avec lui.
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

// MARK: - Données

extension AppDependencies {
    /// Les exports JSON et CSV, avec la version de l'app et celle du contenu.
    private static func makeExporter(container: ModelContainer, content: ContentLibrary) -> any DataExporter {
        SwiftDataExporter(container: container, appVersion: appVersion, contentVersion: content.contentVersion,
                          exerciseNames: { content.exercise(id: $0)?.name.localized })
    }

    /// Les correspondances Hevy retenues, dans la suite de préférences que la suppression totale vide, et l'import qui les lit :
    /// il écrit les séances sans les doublons de la montre et recalcule les records par le seul service des records.
    private static func makeHevy(_ wiring: Wiring, stores: RefresherStores, records: RecordsService,
                                 library: ContentLibrary) -> (UserDefaultsHevyMappingStore, HevyImporter) {
        let mappings = UserDefaultsHevyMappingStore(suiteName: wiring.defaultsSuite)
        let importer = HevyImporter(workouts: DeduplicatingWorkoutRepository(base: stores.storedWorkouts),
                                    userExercises: stores.userExercises, records: records, mappings: mappings, library: library,
                                    calendar: wiring.calendar, now: wiring.now)
        return (mappings, importer)
    }

    /// Efface le magasin, les photos de corps et leur export, les préférences, les notifications, l'instantané du widget, les
    /// exports, le fichier GPX à partager et les rapports de diagnostic. Elle attend la fin d'un rafraîchissement en cours,
    /// qui republierait l'instantané effacé. Le dépôt des photos de corps est celui du câblage, que lit aussi leur service :
    /// jamais un second sur le même dossier.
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

// MARK: - Doublures des tests d'interface

extension AppDependencies.Wiring {
    #if DEBUG
    /// Les modes des tests d'interface (mémoire, disque) n'écrivent ni dans les préférences, ni dans le groupe d'apps, ni dans
    /// les notifications, ni dans le dossier des photos de corps de l'app réelle. L'écran en direct y a l'autorisation ;
    /// l'onboarding garde le refus.
    mutating func useMemoryDoubles(defaultsSuite suite: String) {
        defaultsSuite = suite
        notifications = StubNotificationAuthorizer(granted: false)
        liveSessionNotifications = StubNotificationAuthorizer(granted: true)
        widgets = StubWidgetPublisher()
        morningScore = StubNotificationScheduler()
        restNotifier = StubRestTimerNotifier()
        supplementReminders = StubSupplementReminderScheduler()
        bedtimeReminders = StubBedtimeReminderScheduler()
        bodyPhotoReminders = StubBodyPhotoReminderScheduler()
        sessionActivity = StubSessionActivityController()
        run = .stubs
        bodyPhotos = InMemoryBodyPhotoStore()
        healthWriter = nil
        supplementHealth = nil
        healthEraser = StubHealthEraser()
        notificationCanceling = nil
        notificationStatus = { .authorized }
        backgroundDelivery = nil
    }
    #endif
}
