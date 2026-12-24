import Foundation
import PulseContent
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

extension AppDependencies {
    /// The repositories the day's pass reads.
    struct RefresherStores {
        var profiles: any ProfileRepository
        var programs: any ProgramRepository
        var recovery: any RecoveryRepository
        /// The raw repository, duplicates included: that of `WorkoutHistory`. The anti-interference rules read the sessions without them.
        var storedWorkouts: any WorkoutRepository
        var scheduledDays: any ScheduledDayRepository
        var userExercises: any UserExerciseRepository
        var bodyMeasurements: any BodyMeasurementRepository
        var healthCache: any HealthSampleCache
        var activity: any DayActivityLog
        var planning: PlanningService
        /// The store: moving the Apple Health values and the Pulse run tracks (best efforts) read it.
        var container: ModelContainer
        /// The best efforts cache, the same as the run's: its writes go through a single actor.
        var runBestEfforts: any RunBestEffortStore
        /// Ongoing pains: the day's session drops the exercises that load a painful area (#245).
        var pains: PainService
    }

    /// The only service for ongoing pains (#245), on the synced store.
    static func makePains(_ wiring: Wiring, container: ModelContainer, content: ContentLibrary) -> PainService {
        PainService(repository: SwiftDataPainEpisodeRepository(modelContainer: container), library: content,
                    calendar: wiring.calendar, now: wiring.now)
    }

    /// The day's pass: the nights, then the runs and the bike rides when the Apple Health source can read them (spec M6 §3),
    /// weight and body fat (spec M7 §14), the best efforts of runs (Pulse and Apple Health), the anti-interference
    /// rules (§9), and the streak and the week published with the widget snapshot (§11).
    static func makeRefresher(_ wiring: Wiring, stores: RefresherStores, scores: DailyScoreService,
                              cycle: CycleTracking?) -> DayRefresher {
        let calendar = wiring.calendar
        let workouts = DeduplicatingWorkoutRepository(base: stores.storedWorkouts)
        let workoutHistory = (wiring.healthSource as? any HealthWorkoutSource).map { source in
            // The raw repository: imported sessions must stay visible to be aligned, duplicates included. Workouts
            // that Pulse wrote to Apple Health are not imported again.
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

    /// « Tenir compte de mon cycle » (#243): the setting kept in the preferences suite that the full deletion clears, and
    /// the rules read by the app's Apple Health source (the scenario in demo mode). Without Apple Health, the setting is not offered.
    static func makeCycle(_ wiring: Wiring) -> CycleTracking? {
        guard !(wiring.healthSource is UnavailableHealthSource),
              let source = wiring.healthSource as? any HealthCycleSource else { return nil }
        return CycleTracking(store: UserDefaultsCyclePreferenceStore(suiteName: wiring.defaultsSuite), source: source,
                             calendar: wiring.calendar)
    }
}
