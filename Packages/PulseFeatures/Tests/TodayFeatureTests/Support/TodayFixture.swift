// swiftlint:disable force_unwrapping
import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing
@testable import TodayFeature

/// Calendrier grégorien Europe/Paris en français et dates locales de Paris.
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

/// Une horloge que le test peut avancer.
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

/// Une source Apple Santé qu'on peut faire échouer après coup, au-dessus d'un scénario.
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

/// Les doublures d'un écran d'accueil, le rafraîchisseur du jour construit dessus, et le modèle.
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
    /// Ce que l'appareil retient d'une fois sur l'autre : la demande d'accès à Apple Santé.
    let once = InMemoryOnceLog()
    /// Les questions de rattrapage refusées : partagées par tous les modèles de la fixture, comme sur l'appareil.
    let dismissals = InMemoryCatchUpDismissals()
    /// Les bilans de fin de bloc écartés (#247), partagés de même.
    let blockDismissals = InMemoryBlockReviewDismissals()
    let scheduledDays = InMemoryScheduledDayRepository(calendar: TodayClock.calendar)
    let planning: PlanningService
    /// Les douleurs en cours d'année (#245), lues par le passage du jour, la séance et l'accueil.
    let painEpisodes = InMemoryPainEpisodeRepository()
    let environment: TodayEnvironment

    /// `health` remplace la source du scénario (par exemple une source qui compte ses lectures) ; `recovery` le dépôt des scores.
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

    /// Un profil terminé, avec le programme `templateID` adopté ; `since` date l'onboarding et le programme (l'instant de l'horloge
    /// par défaut) : le rattrapage ne propose pas les jours d'avant.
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
