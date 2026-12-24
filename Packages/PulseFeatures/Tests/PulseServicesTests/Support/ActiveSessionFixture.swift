import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// An active session service on in-memory repositories, with a clock that can be advanced, shared by the active session
/// suites. The clock starts on Monday, November 2, 2026 at 8:00.
struct ActiveSessionFixture {
    let clock = MutableClock("2026-11-02T08:00")
    let store: any ActiveSessionStore
    let memoryStore = InMemoryActiveSessionStore()
    let workouts = InMemoryWorkoutRepository()
    /// The service's session repository: `workouts`, or a fake on top of it that throws on the `failingWorkoutSaveAt`-th write.
    let workoutStore: any WorkoutRepository
    let profiles = InMemoryProfileRepository()
    let settings = InMemoryExerciseSettingsRepository()
    let userExercises = InMemoryUserExerciseRepository()
    let notifier = StubRestTimerNotifier()
    let activity = StubSessionActivityController()
    let sessionPhotos = InMemorySessionPhotoRepository()
    /// The pains during the year (#245) that the service reads.
    let pains = InMemoryPainEpisodeRepository()
    /// The usage statistics the service reports.
    let analytics = RecordingAnalytics()

    init(store: (any ActiveSessionStore)? = nil, failingWorkoutSaveAt: Int? = nil) {
        self.store = store ?? memoryStore
        let workouts = workouts
        workoutStore = failingWorkoutSaveAt.map { CountingWorkoutRepository(inner: workouts, failingAtSave: $0) } ?? workouts
    }

    /// A new service on the same repositories: what the app finds after a relaunch.
    func makeService() -> ActiveSessionService {
        let clock = clock
        let records = RecordsService(workouts: workoutStore, records: InMemoryPersonalRecordRepository(), userExercises: userExercises,
                                     library: .bundled, now: { clock.now })
        return ActiveSessionService(store: store, workouts: workoutStore, profiles: profiles, settings: settings,
                                    userExercises: userExercises, records: records, library: .bundled, restNotifier: notifier,
                                    activity: activity, calendar: TestClock.calendar, now: { clock.now },
                                    sessionPhotos: sessionPhotos,
                                    pains: PainService(repository: pains, library: .bundled, calendar: TestClock.calendar,
                                                       now: { clock.now }),
                                    analytics: analytics)
    }

    /// A session finished last week with these sets, in order.
    func seedHistory(_ sets: [WorkoutSet]) async throws {
        let ordered = sets.enumerated().map { index, set in
            var set = set
            set.order = index
            return set
        }
        let day = TestClock.date("2026-10-26T08:00")
        try await workouts.save(WorkoutSession(startedAt: day, kind: .strength, source: .pulse, status: .completed, title: "Push",
                                               sets: ordered, createdAt: day, updatedAt: day))
    }

    func setRestNotifications(enabled: Bool) async throws {
        try await profiles.save(UserProfile(restTimerNotificationEnabled: enabled, createdAt: .t0, updatedAt: .t0))
    }

    /// The recorded session, read back from the snapshot.
    func stored() async throws -> LiveSession? {
        guard let snapshot = try await store.load() else { return nil }
        return LiveSession.decode(snapshot.payload)
    }

    /// Bench (rest 120 s, history 60 × 12, 70 × 5, 70 × 5) then pec deck (60 s, no history), on a tired day:
    /// bench in 2 sets 60 × 12 and 70 × 5, rest 165 s.
    static let pushLaunch = LiveFixtures.launch(
        LiveFixtures.day([LiveFixtures.exercise(LiveFixtures.bench, order: 0, rpe: 8, rest: 120),
                          LiveFixtures.exercise(LiveFixtures.pecDeck, order: 1, rpe: 7, rest: 60)]),
        .moderateFatigue)

    /// A service started on `pushLaunch`, with the bench history.
    func startPush() async throws -> (ActiveSessionService, LiveSession) {
        try await seedHistory(LiveFixtures.rampingBench)
        let service = makeService()
        return (service, try await service.start(Self.pushLaunch))
    }
}

/// A snapshot whose write can be made to fail.
actor FailingActiveSessionStore: ActiveSessionStore {
    private let inner = InMemoryActiveSessionStore()
    private var failsOnSave = false

    struct Failure: Error {}

    func setFailsOnSave(_ value: Bool) {
        failsOnSave = value
    }

    func load() async throws -> ActiveSessionSnapshot? {
        try await inner.load()
    }

    func save(_ snapshot: ActiveSessionSnapshot) async throws {
        if failsOnSave { throw Failure() }
        try await inner.save(snapshot)
    }

    func clear() async throws {
        try await inner.clear()
    }
}
