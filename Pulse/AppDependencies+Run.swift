import Foundation
import PulseDomain
import PulseHealth
import PulsePersistence
import PulseServices
import RunFeature
import SwiftData

// MARK: - Run

extension AppDependencies {
    /// The run adapters, the mixed day's included, which differ between the real app, the UI test modes and the tests.
    struct RunAdapters {
        var recorder: any RunWorkoutRecording
        /// The same object as `recorder` in the real app with Apple Health; `nil` otherwise.
        var healthSession: HealthKitRunRecorder?
        var location: any RunLocationTracking
        var announcer: any RunAnnouncing
        var activity: any RunActivityControlling
        var reminders: any RunReminderScheduling
        /// The mixed day's HealthKit workout and Live Activity; it speaks with the run's `announcer`.
        var mixed: MixedAdapters

        /// Without a HealthKit session (no Apple Health, launch scenario), the run writes nothing to Health, nor does the
        /// mixed day, which records its own workout (indoor cross training) next to the run's.
        static func live(healthSession: HealthKitRunRecorder?, reminders: any RunReminderScheduling) -> RunAdapters {
            RunAdapters(recorder: healthSession ?? StubRunWorkoutRecorder(access: .unavailable, grantedOnRequest: .unavailable),
                        healthSession: healthSession, location: CoreLocationRunTracker(), announcer: SpeechRunAnnouncer(),
                        activity: RunActivityController(), reminders: reminders,
                        mixed: .live(healthSession: healthSession != nil ? HealthKitRunRecorder(kind: .indoorCrossTraining) : nil))
        }

        /// No real location, voice, Live Activity, notification or Health write.
        static var stubs: RunAdapters {
            RunAdapters(recorder: StubRunWorkoutRecorder(access: .unavailable, grantedOnRequest: .unavailable),
                        healthSession: nil, location: StubRunLocationTracker(), announcer: StubRunAnnouncer(),
                        activity: StubRunActivityController(), reminders: StubRunReminderScheduler(), mixed: .stubs)
        }
    }

    /// The app's run, assembled once at launch.
    struct RunDependencies: Sendable {
        /// The only path to the run in progress: the run screen, the « Reprendre la course » banner and the run Live Activity
        /// buttons.
        let service: RunSessionService
        /// The Pulse run tracks, synced: the recap and the session detail screen read them.
        let tracks: any RunTrackRepository
        /// The voice announcements, in the preferences suite that the full deletion clears.
        let preferences: any RunPreferencesStore
        /// The best efforts of Pulse runs (5 km, 10 km, half marathon records), local in the preferences suite.
        let bestEfforts: any RunBestEffortStore
        /// The run's HealthKit session, which `AppDelegate` has resume the one the system kept after a crash;
        /// `nil` without Apple Health, with a launch scenario, in memory mode and in tests.
        let healthSession: HealthKitRunRecorder?

        /// `workouts` hides the watch duplicates: a recorded Pulse run keeps the live HR in the store.
        /// `bestEfforts`: the best efforts cache, shared with the day's pass.
        init(_ wiring: Wiring, container: ModelContainer, workouts: any WorkoutRepository, profiles: any ProfileRepository,
             bestEfforts: any RunBestEffortStore) {
            let adapters = wiring.run
            let tracks = SwiftDataRunTrackRepository(modelContainer: container)
            let preferences = UserDefaultsRunPreferencesStore(suiteName: wiring.defaultsSuite)
            service = RunSessionService(
                recorder: adapters.recorder, location: adapters.location, announcer: adapters.announcer,
                activity: adapters.activity, reminders: adapters.reminders,
                drafts: SwiftDataRunDraftStore(modelContainer: container), workouts: workouts, tracks: tracks,
                profiles: profiles, preferences: preferences, spokenText: RunText.spokenText(for:), now: wiring.now,
                calendar: wiring.calendar, bestEfforts: bestEfforts, analytics: wiring.analytics)
            self.tracks = tracks
            self.preferences = preferences
            self.bestEfforts = bestEfforts
            healthSession = adapters.healthSession
        }
    }
}
