import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// A clock the test can advance.
final class MutableClock: Sendable {
    private let value: Mutex<Date>

    init(_ text: String) {
        value = Mutex(TestClock.date(text))
    }

    init(date: Date) {
        value = Mutex(date)
    }

    var now: Date { value.withLock { $0 } }

    func set(_ text: String) {
        value.withLock { $0 = TestClock.date(text) }
    }

    func set(date: Date) {
        value.withLock { $0 = date }
    }
}

/// An Apple Health source that can be made to fail afterwards, and that counts the change reads requested.
actor SwitchableHealthSource: HealthSampleSource {
    private let inner: any HealthSampleSource
    private var fails = false
    private(set) var changeCalls = 0

    init(_ inner: any HealthSampleSource) {
        self.inner = inner
    }

    func setFails(_ value: Bool) {
        fails = value
    }

    private func check() throws {
        if fails { throw UnavailableHealthSource.Failure.unavailable }
    }

    func requestAuthorization() async throws { try check() }

    func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        changeCalls += 1
        try check()
        return try await inner.changes(of: signal, since: anchor, from: start)
    }

    func profileHints() async throws -> HealthProfileHints {
        try check()
        return try await inner.profileHints()
    }
}

/// A scheduler that suspends each scheduling behind a gate before handing it to the fake.
struct HoldingNotificationScheduler: NotificationScheduling {
    let inner: StubNotificationScheduler
    let gate: Gate

    func scheduleMorningScore(_ message: MorningScoreMessage, at fireDate: Date?) async {
        await gate.pass()
        await inner.scheduleMorningScore(message, at: fireDate)
    }

    func cancelMorningScore() async {
        await inner.cancelMorningScore()
    }
}

/// A publisher that suspends each publication behind a gate before handing it to the fake.
struct HoldingWidgetPublisher: WidgetPublishing {
    let inner: StubWidgetPublisher
    let gate: Gate

    func publish(_ snapshot: WidgetSnapshot) async {
        await gate.pass()
        await inner.publish(snapshot)
    }

    func publishTheme(_ theme: Theme) async {
        await inner.publishTheme(theme)
    }

    func publishAppearance(_ appearance: Appearance) async {
        await inner.publishAppearance(appearance)
    }

    func clear() async {
        await inner.clear()
    }
}

/// A dated week that suspends each write behind a gate before handing it to the repository.
struct HoldingScheduledDayRepository: ScheduledDayRepository {
    let inner: any ScheduledDayRepository
    let gate: Gate

    func days(from: Date, to: Date) async throws -> [ScheduledDay] {
        try await inner.days(from: from, to: to)
    }

    func save(_ day: ScheduledDay) async throws {
        await gate.pass()
        try await inner.save(day)
    }

    func delete(id: UUID) async throws {
        await gate.pass()
        try await inner.delete(id: id)
    }
}

/// A day refresher on top of in-memory repositories and fakes, that the test can read back.
struct RefresherFixture {
    let profiles = InMemoryProfileRepository()
    let programs = FailingProgramRepository()
    let recovery: InMemoryRecoveryRepository
    let source: SwitchableHealthSource
    let widgets = StubWidgetPublisher()
    let notifications: StubNotificationScheduler
    let activity = InMemoryDayActivityLog()
    let scheduled = InMemoryScheduledDayRepository(calendar: TestClock.calendar)
    let workouts = InMemoryWorkoutRepository()
    let measurements = InMemoryBodyMeasurementRepository()
    let runTracks = InMemoryRunTrackRepository()
    let runBestEfforts = InMemoryRunBestEffortStore()
    /// The pains during the year (#245) that the run reads.
    let pains = InMemoryPainEpisodeRepository()
    let clock: MutableClock
    let refresher: DayRefresher
    /// The Planning service given to the run, with `planning`: its writes go through the run's queue.
    let planningService: PlanningService?

    /// Without `adopt`, there is no profile and no program. With `gate`, each scheduled notification waits for the gate to open;
    /// with `publishGate`, each snapshot publication. With `planning`, the run applies the anti-interference rules
    /// and publishes the streak and the week; with `planningGate` as well, each write of the Planning service waits for the gate.
    /// `relocation` is the move of Apple Health values started before the reads. `nightSource` replaces the scenario for
    /// nights only: sessions and body still read it.
    init(scenario: HealthScenario, at start: String = "2026-11-02T08:00", holdingNotificationsAt gate: Gate? = nil,
         holdingPublishesAt publishGate: Gate? = nil, holdingPlanningWritesAt planningGate: Gate? = nil, planning: Bool = false,
         bodySamples: [BodySignal: [CachedHealthSample]] = [:], relocation: (any HealthDataRelocating)? = nil,
         nightSource: (any HealthSampleSource)? = nil, cycle: CycleTracking? = nil) {
        let calendar = TestClock.calendar
        let clock = MutableClock(start)
        let recovery = InMemoryRecoveryRepository(calendar: calendar)
        var scenarioSource = ScenarioHealthSource(scenario: scenario, now: clock.now, calendar: calendar)
        scenarioSource.bodySamples = bodySamples
        let source = SwitchableHealthSource(nightSource ?? scenarioSource)
        let notifications = StubNotificationScheduler()
        let scheduler: any NotificationScheduling = gate.map { HoldingNotificationScheduler(inner: notifications, gate: $0) }
            ?? notifications
        var publisher: any WidgetPublishing = widgets
        if let publishGate {
            publisher = HoldingWidgetPublisher(inner: widgets, gate: publishGate)
        }
        self.clock = clock
        self.recovery = recovery
        self.source = source
        self.notifications = notifications
        let rules = planning ? AntiInterferenceService(
            profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduled,
            userExercises: InMemoryUserExerciseRepository(), library: .bundled, calendar: calendar, now: { clock.now }) : nil
        var planningDays: any ScheduledDayRepository = scheduled
        if let planningGate {
            planningDays = HoldingScheduledDayRepository(inner: scheduled, gate: planningGate)
        }
        let planningService = planning ? PlanningService(profiles: profiles, programs: programs, workouts: workouts,
                                                         scheduledDays: planningDays, calendar: calendar, now: { clock.now }) : nil
        self.planningService = planningService
        refresher = DayRefresher(
            profiles: profiles, programs: programs, recovery: recovery,
            nightHistory: NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar),
            scores: DailyScoreService(recovery: recovery, calendar: calendar),
            widgets: publisher, notifications: scheduler, activity: activity, scheduledDays: scheduled,
            workoutHistory: WorkoutHistory(source: scenarioSource, cache: InMemoryHealthSampleCache(), workouts: workouts,
                                           profiles: profiles, windows: InMemoryHealthReadWindowStore(),
                                           calendar: calendar),
            bodyHistory: BodyHistory(source: scenarioSource, cache: InMemoryHealthSampleCache(), measurements: measurements,
                                     profiles: profiles, windows: InMemoryHealthReadWindowStore(), calendar: calendar),
            antiInterference: rules, planning: planningService, relocation: relocation,
            runBestEfforts: RunBestEffortIndex(workouts: workouts, tracks: runTracks, store: runBestEfforts),
            pains: PainService(repository: pains, library: .bundled, calendar: calendar, now: { clock.now }), cycle: cycle,
            calendar: calendar, now: { clock.now })
    }

    /// PPL 3 adopted (Monday Push, Tuesday rest), and a profile whose onboarding is finished, unless `onboarded` is false,
    /// with the sleep goal `sleepGoalMinutes`.
    func adopt(onboarded: Bool = true, sleepGoalMinutes: Int? = nil) async throws {
        let library = ContentLibrary.bundled
        let template = try #require(library.programTemplate(id: "ppl-3"))
        let program = ProgramAdopter(library: library).adopt(
            template, equipment: .fullGym, painAreas: [], restWeekdays: [], now: clock.now)
        try await programs.save(program)
        try await profiles.save(UserProfile(
            sleepGoalMinutes: sleepGoalMinutes, onboardingCompletedAt: onboarded ? clock.now : nil, activeProgramID: program.id,
            createdAt: clock.now, updatedAt: clock.now))
    }

    func score(on text: String) async throws -> DailyRecovery? {
        let day = TestClock.date(text)
        let next = TestClock.calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return try await recovery.dailyRecoveries(from: day, to: next).first
    }
}
