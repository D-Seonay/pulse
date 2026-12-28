import Foundation
import MixedSessionFeature
import PulseContent
import PulseDomain
import PulseHealth
import PulsePersistence
import PulseServices
import SwiftData

// MARK: - Mixed day

extension AppDependencies {
    /// The mixed day adapters, part of the run's (`RunAdapters.mixed`): they differ between the real app, the UI test modes
    /// and the tests.
    struct MixedAdapters {
        var recorder: any RunWorkoutRecording
        /// The same object as `recorder` in the real app with Apple Health; `nil` otherwise.
        var healthSession: HealthKitRunRecorder?
        var activity: any MixedActivityControlling

        /// Without a HealthKit session (no Apple Health, launch scenario), the mixed day writes nothing to Health.
        static func live(healthSession: HealthKitRunRecorder?) -> MixedAdapters {
            MixedAdapters(recorder: healthSession ?? StubRunWorkoutRecorder(access: .unavailable, grantedOnRequest: .unavailable),
                          healthSession: healthSession, activity: MixedActivityController())
        }

        /// No Live Activity and no Health write.
        static var stubs: MixedAdapters {
            MixedAdapters(recorder: StubRunWorkoutRecorder(access: .unavailable, grantedOnRequest: .unavailable),
                          healthSession: nil, activity: NoMixedActivity())
        }
    }

    /// The app's mixed day (Hyrox style), assembled once at launch.
    struct MixedDependencies: Sendable {
        /// The only path to the mixed day in progress: its screens, the resume bar and the Live Activity buttons.
        let service: MixedSessionService
        /// The mixed day's HealthKit session (indoor cross training), which `AppDelegate` has resume the one the system kept
        /// after a crash; `nil` without Apple Health, with a launch scenario, in memory mode and in tests.
        let healthSession: HealthKitRunRecorder?

        /// The voice announcements follow the run's voice and its setting, read from the same preferences suite (the store
        /// keeps nothing itself). `workouts` hides the watch duplicates, like the run's. The draft is local; the owed recap lives
        /// in the preferences suite that the full deletion clears.
        init(_ wiring: Wiring, container: ModelContainer, workouts: any WorkoutRepository, content: ContentLibrary) {
            let adapters = wiring.run.mixed
            service = MixedSessionService(
                recorder: adapters.recorder, announcer: wiring.run.announcer, activity: adapters.activity,
                drafts: SwiftDataMixedDraftStore(modelContainer: container), workouts: workouts,
                preferences: UserDefaultsRunPreferencesStore(suiteName: wiring.defaultsSuite),
                stepName: { content.exercise(id: $0)?.name.localized ?? $0 }, analytics: wiring.analytics,
                pendingRecaps: UserDefaultsMixedRecapPendingStore(suiteName: wiring.defaultsSuite), now: wiring.now)
            healthSession = adapters.healthSession
        }
    }

    /// The mixed day does not start during a strength session or a run, which the root reads from the tabs' coordinators.
    func mixedEnvironment(isStrengthSessionActive: @escaping @MainActor () -> Bool,
                          isRunActive: @escaping @MainActor () -> Bool) -> MixedEnvironment {
        MixedEnvironment(service: mixed.service, content: content, isStrengthSessionActive: isStrengthSessionActive,
                         isRunActive: isRunActive)
    }
}

/// No mixed-day Live Activity: the UI test modes and the tests.
private struct NoMixedActivity: MixedActivityControlling {
    func start(_ state: MixedActivityState) async {}
    func update(_ state: MixedActivityState) async {}
    func end() async {}
    func endAll() async {}
    func endInterrupted() async {}
}
