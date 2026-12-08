import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// Une horloge que le test peut avancer.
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

/// Une source Apple Santé qu'on peut faire échouer après coup, et qui compte les lectures de changements demandées.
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

/// Un planificateur qui suspend chaque planification derrière une porte avant de la confier à la doublure.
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

/// Un publicateur qui suspend chaque publication derrière une porte avant de la confier à la doublure.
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

/// Une semaine datée qui suspend chaque écriture derrière une porte avant de la confier au dépôt.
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

/// Un rafraîchisseur du jour au-dessus de dépôts et de doublures en mémoire, que le test peut relire.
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
    /// Les douleurs en cours d'année (#245) que lit le passage.
    let pains = InMemoryPainEpisodeRepository()
    let clock: MutableClock
    let refresher: DayRefresher
    /// Le service du Planning donné au passage, avec `planning` : ses écritures passent par la file du passage.
    let planningService: PlanningService?

    /// Sans `adopt`, il n'y a ni profil ni programme. Avec `gate`, chaque notification planifiée attend que la porte s'ouvre ;
    /// avec `publishGate`, chaque publication de l'instantané. Avec `planning`, le passage applique les règles anti-interférence
    /// et publie la série et la semaine ; avec `planningGate` en plus, chaque écriture du service du Planning attend la porte.
    /// `relocation` est le déplacement des valeurs Apple Santé lancé avant les lectures. `nightSource` remplace le scénario pour
    /// les nuits seulement : les séances et le corps le lisent toujours.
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
            calendar: calendar,
            now: { clock.now })
    }

    /// PPL 3 adopté (lundi Push, mardi repos), et un profil dont l'onboarding est terminé, sauf si `onboarded` est faux,
    /// avec l'objectif de sommeil `sleepGoalMinutes`.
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
