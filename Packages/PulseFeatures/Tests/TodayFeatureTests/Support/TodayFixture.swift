// swiftlint:disable force_unwrapping
import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing
@testable import TodayFeature

/// Gregorian Europe/Paris calendar in French and local Paris dates.
enum TodayClock {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    static func date(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: text)!
    }
}

/// A clock the test can advance.
final class MutableClock: Sendable {
    private let value: Mutex<Date>

    init(_ text: String) {
        value = Mutex(TodayClock.date(text))
    }

    var now: Date { value.withLock { $0 } }

    func set(_ text: String) {
        value.withLock { $0 = TodayClock.date(text) }
    }
}

/// An Apple Health source that can be made to fail afterwards, on top of a scenario.
actor SwitchableHealthSource: HealthSampleSource {
    private let inner: any HealthSampleSource
    private var fails = false

    init(_ inner: any HealthSampleSource) {
        self.inner = inner
    }

    func setFails(_ value: Bool) {
        fails = value
    }

    private func check() throws {
        if fails { throw UnavailableHealthSource.Failure.unavailable }
    }

    func requestAuthorization() async throws {
        try check()
        try await inner.requestAuthorization()
    }

    func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        try check()
        return try await inner.changes(of: signal, since: anchor, from: start)
    }

    func profileHints() async throws -> HealthProfileHints {
        try check()
        return try await inner.profileHints()
    }
}

/// The fakes of a home screen, the daily refresher built on them, and the model.
@MainActor
struct TodayFixture {
    let profiles = InMemoryProfileRepository()
    let programs = InMemoryProgramRepository()
    let workouts = InMemoryWorkoutRepository()
    let userExercises = InMemoryUserExerciseRepository()
    let exerciseSettings = InMemoryExerciseSettingsRepository()
    let recovery: any RecoveryRepository
    let liveSession: ActiveSessionService
    let source: SwitchableHealthSource
    let clock: MutableClock
    /// What the device remembers from one time to the next: the request for Apple Health access.
    let once = InMemoryOnceLog()
    /// The refused catch-up questions: shared by all the fixture models, as on the device.
    let dismissals = InMemoryCatchUpDismissals()
    /// The dismissed end-of-block recaps (#247), shared the same way.
    let blockDismissals = InMemoryBlockReviewDismissals()
    let scheduledDays = InMemoryScheduledDayRepository(calendar: TodayClock.calendar)
    let planning: PlanningService
    /// The pain episodes during the year (#245), read by the daily run, the session and the home screen.
    let painEpisodes = InMemoryPainEpisodeRepository()
    let environment: TodayEnvironment

    /// `health` replaces the scenario source (for example a source that counts its reads); `recovery` the score repository.
    init(scenario: HealthScenario = .goodNight, at start: String = "2026-11-02T08:00",
         health: (any HealthSampleSource)? = nil, recovery: (any RecoveryRepository)? = nil) {
        let calendar = TodayClock.calendar
        let clock = MutableClock(start)
        self.clock = clock
        let scenarioSource = ScenarioHealthSource(scenario: scenario, now: clock.now, calendar: calendar)
        source = SwitchableHealthSource(health ?? scenarioSource)
        let recovery = recovery ?? InMemoryRecoveryRepository(calendar: calendar)
        self.recovery = recovery
        let healthCache = InMemoryHealthSampleCache()
        let planning = PlanningService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduledDays,
                                       calendar: calendar, now: { clock.now })
        self.planning = planning
        let pains = PainService(repository: painEpisodes, library: .bundled, calendar: calendar, now: { clock.now })
        let refresher = DayRefresher(
            profiles: profiles, programs: programs, recovery: recovery,
            nightHistory: NightHistory(source: source, cache: healthCache, calendar: calendar),
            scores: DailyScoreService(recovery: recovery, calendar: calendar),
            widgets: StubWidgetPublisher(), notifications: StubNotificationScheduler(), activity: InMemoryDayActivityLog(),
            scheduledDays: scheduledDays, planning: planning, pains: pains, calendar: calendar, now: { clock.now })
        let records = RecordsService(workouts: workouts, records: InMemoryPersonalRecordRepository(), userExercises: userExercises,
                                     library: .bundled, now: { clock.now })
        liveSession = ActiveSessionService(
            store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: exerciseSettings,
            userExercises: userExercises, records: records, library: .bundled, restNotifier: StubRestTimerNotifier(),
            activity: StubSessionActivityController(), calendar: calendar, now: { clock.now }, pains: pains)
        environment = TodayEnvironment(
            refresher: refresher, workouts: workouts, userExercises: userExercises, exerciseSettings: exerciseSettings,
            activeSession: liveSession, library: .bundled, calendar: calendar, now: { clock.now },
            nights: NightDetailService(cache: healthCache, calendar: calendar, now: { clock.now }),
            healthAccess: HealthAccess(source: source, cache: healthCache, once: once),
            planning: planning, catchUpDismissals: dismissals, pains: pains, blockReviewDismissals: blockDismissals)
    }

    func makeModel() -> TodayModel {
        TodayModel(environment: environment)
    }

    /// A finished profile, with the program `templateID` adopted; `since` dates the onboarding and the program (the clock
    /// instant by default): the catch-up does not offer the days before.
    @discardableResult
    func adopt(_ templateID: String, firstName: String? = nil, since: Date? = nil) async throws -> Program {
        let start = since ?? clock.now
        let library = ContentLibrary.bundled
        let template = try #require(library.programTemplate(id: templateID))
        let program = ProgramAdopter(library: library).adopt(
            template, equipment: .fullGym, painAreas: [], restWeekdays: [], now: start)
        try await programs.save(program)
        try await profiles.save(UserProfile(
            firstName: firstName, onboardingCompletedAt: start, activeProgramID: program.id,
            createdAt: start, updatedAt: start))
        return program
    }
}
// swiftlint:enable force_unwrapping
