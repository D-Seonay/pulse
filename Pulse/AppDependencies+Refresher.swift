import Foundation
import PulseContent
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

extension AppDependencies {
    /// Les dépôts que lit le passage du jour.
    struct RefresherStores {
        var profiles: any ProfileRepository
        var programs: any ProgramRepository
        var recovery: any RecoveryRepository
        /// Le dépôt brut, doublons compris : celui de `WorkoutHistory`. Les règles anti-interférence lisent les séances sans eux.
        var storedWorkouts: any WorkoutRepository
        var scheduledDays: any ScheduledDayRepository
        var userExercises: any UserExerciseRepository
        var bodyMeasurements: any BodyMeasurementRepository
        var healthCache: any HealthSampleCache
        var activity: any DayActivityLog
        var planning: PlanningService
        /// Le magasin : le déplacement des valeurs Apple Santé et les tracés des courses Pulse (meilleurs segments) le lisent.
        var container: ModelContainer
        /// Le cache des meilleurs segments, le même que celui de la course : ses écritures passent par un seul acteur.
        var runBestEfforts: any RunBestEffortStore
        /// Les douleurs en cours d'année : la séance du jour écarte les exercices qui sollicitent une zone douloureuse (#245).
        var pains: PainService
    }

    /// Le seul service des douleurs en cours d'année (#245), sur le magasin synchronisé.
    static func makePains(_ wiring: Wiring, container: ModelContainer, content: ContentLibrary) -> PainService {
        PainService(repository: SwiftDataPainEpisodeRepository(modelContainer: container), library: content,
                    calendar: wiring.calendar, now: wiring.now)
    }

    /// Le passage du jour : les nuits, puis les courses et les vélos quand la source Apple Santé sait les lire (spec M6 §3), le
    /// poids et la masse grasse (spec M7 §14), les meilleurs segments des courses (Pulse et Apple Santé), les règles
    /// anti-interférence (§9), et la série et la semaine publiées avec l'instantané du widget (§11).
    static func makeRefresher(_ wiring: Wiring, stores: RefresherStores, scores: DailyScoreService,
                              cycle: CycleTracking?) -> DayRefresher {
        let calendar = wiring.calendar
        let workouts = DeduplicatingWorkoutRepository(base: stores.storedWorkouts)
        let workoutHistory = (wiring.healthSource as? any HealthWorkoutSource).map { source in
            // Le dépôt brut : les séances importées doivent rester visibles pour être alignées, doublons compris. Les entraînements
            // que Pulse a écrits dans Apple Santé ne sont pas réimportés.
            WorkoutHistory(source: source, cache: stores.healthCache, workouts: stores.storedWorkouts, profiles: stores.profiles,
                           windows: UserDefaultsHealthReadWindowStore(suiteName: wiring.defaultsSuite), calendar: calendar,
                           ownBundleIdentifier: Bundle.main.bundleIdentifier)
        }
        let bodyHistory = (wiring.healthSource as? any HealthBodySource).map { source in
            BodyHistory(source: source, cache: stores.healthCache, measurements: stores.bodyMeasurements,
                        profiles: stores.profiles, windows: UserDefaultsHealthReadWindowStore(suiteName: wiring.defaultsSuite),
                        calendar: calendar)
        }
        return DayRefresher(
            profiles: stores.profiles, programs: stores.programs, recovery: stores.recovery,
            nightHistory: NightHistory(source: wiring.healthSource, cache: stores.healthCache, calendar: calendar,
                                       windows: UserDefaultsHealthReadWindowStore(suiteName: wiring.defaultsSuite)),
            scores: scores,
            widgets: wiring.widgets, notifications: wiring.morningScore, activity: stores.activity,
            scheduledDays: stores.scheduledDays, workoutHistory: workoutHistory, bodyHistory: bodyHistory,
            antiInterference: AntiInterferenceService(
                profiles: stores.profiles, programs: stores.programs, workouts: workouts, scheduledDays: stores.scheduledDays,
                userExercises: stores.userExercises, library: .bundled, calendar: calendar, now: wiring.now),
            planning: stores.planning, relocation: SwiftDataHealthDataRelocation(modelContainer: stores.container),
            runBestEfforts: RunBestEffortIndex(
                workouts: stores.storedWorkouts, tracks: SwiftDataRunTrackRepository(modelContainer: stores.container),
                store: stores.runBestEfforts, health: wiring.healthSource as? any HealthRunPathSource),
            pains: stores.pains, cycle: cycle, calendar: calendar, now: wiring.now)
    }

    /// « Tenir compte de mon cycle » (#243) : le réglage gardé dans la suite de préférences que la suppression totale vide, et
    /// les règles lues par la source Apple Santé de l'app (le scénario en mode démo). Sans Apple Santé, le réglage n'est pas offert.
    static func makeCycle(_ wiring: Wiring) -> CycleTracking? {
        guard !(wiring.healthSource is UnavailableHealthSource),
              let source = wiring.healthSource as? any HealthCycleSource else { return nil }
        return CycleTracking(store: UserDefaultsCyclePreferenceStore(suiteName: wiring.defaultsSuite), source: source,
                             calendar: wiring.calendar)
    }
}
