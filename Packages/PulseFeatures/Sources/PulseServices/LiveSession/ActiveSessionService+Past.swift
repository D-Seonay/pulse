import Foundation
import PulseContent
import PulseDomain

/// Entering a past session (spec M4 §19.4) goes through the same service as the live session, on a separate instance:
/// it can happen during a session in progress without touching its snapshot, its notification or its Live Activity.
extension ActiveSessionService {
    // swiftlint:disable function_parameter_count
    /// A service whose session lives in memory, without rest notification or Live Activity. An entry interrupted by an
    /// app shutdown is lost **(builder's choice)**; only the session saved at the recap counts.
    public static func pastSessions(workouts: any WorkoutRepository, profiles: any ProfileRepository,
                                    settings: any ExerciseSettingsRepository, userExercises: any UserExerciseRepository,
                                    records: RecordsService, library: ContentLibrary, calendar: Calendar,
                                    now: @escaping @Sendable () -> Date,
                                    health: HealthWorkoutExporter? = nil,
                                    analytics: any AnalyticsTracking = NoAnalytics()) -> ActiveSessionService {
        ActiveSessionService(store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: settings,
                             userExercises: userExercises, records: records, library: library, restNotifier: SilentRestNotifier(),
                             activity: SilentSessionActivity(), calendar: calendar, now: now, health: health,
                             analytics: analytics)
    }
    // swiftlint:enable function_parameter_count
}

private struct SilentRestNotifier: RestTimerNotifying {
    func scheduleRestEnd(at date: Date, message: RestEndMessage) async {}
    func cancelRestEnd() async {}
}

private struct SilentSessionActivity: SessionActivityControlling {
    func start(_ state: SessionActivityState) async {}
    func update(_ state: SessionActivityState) async {}
    func end() async {}
    func endAll(except sessionID: UUID?) async {}
}
