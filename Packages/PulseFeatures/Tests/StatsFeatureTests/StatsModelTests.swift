// swiftlint:disable force_unwrapping
import Foundation
import PulseContent
import PulseDomain
import PulseServices
@testable import StatsFeature
import Testing
import TrainFeature

/// An in-memory session repository that counts reads, fails on demand and can suspend the next read.
actor ScriptedWorkouts: WorkoutRepository {
    struct Failure: Error {}

    private let base = InMemoryWorkoutRepository()
    private(set) var reads = 0
    private var failing = false
    private var gateArmed = false
    private var gate: CheckedContinuation<Void, Never>?

    func setFailing(_ failing: Bool) { self.failing = failing }

    /// The next read waits for `releaseGate()`.
    func armGate() { gateArmed = true }
    var isSuspended: Bool { gate != nil }
    func releaseGate() {
        gate?.resume()
        gate = nil
    }

    func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        reads += 1
        if gateArmed {
            gateArmed = false
            await withCheckedContinuation { gate = $0 }
        }
        if failing { throw Failure() }
        return try await base.sessions(from: from, to: to)
    }

    func session(id: UUID) async throws -> WorkoutSession? { try await base.session(id: id) }
    func save(_ session: WorkoutSession) async throws { try await base.save(session) }
    func delete(id: UUID) async throws { try await base.delete(id: id) }
    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        try await base.lastSets(for: exercise, startedBefore: date)
    }
}

@MainActor
struct StatsModelTests {
    let workouts = ScriptedWorkouts()
    let environment: StatsEnvironment

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 12))!
        let clock: @Sendable () -> Date = { now }
        let library = ContentLibrary.bundled
        let profiles = InMemoryProfileRepository()
        let programs = InMemoryProgramRepository()
        let recoveries = InMemoryRecoveryRepository(calendar: calendar)
        let userExercises = InMemoryUserExerciseRepository()
        let personalRecords = InMemoryPersonalRecordRepository()
        let settings = InMemoryExerciseSettingsRepository()
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises, library: library,
                                     now: clock)
        let importer = HevyImporter(workouts: workouts, userExercises: userExercises, records: records,
                                    mappings: InMemoryHevyMappingStore(), library: library, calendar: calendar, now: clock)
        let activeSession = ActiveSessionService(
            store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: settings,
            userExercises: userExercises, records: records, library: library, restNotifier: StubRestTimerNotifier(),
            activity: StubSessionActivityController(), calendar: calendar, now: clock)
        let train = TrainEnvironment(
            profiles: profiles, programs: programs, recovery: recoveries, workouts: workouts, userExercises: userExercises,
            exerciseSettings: settings, personalRecords: personalRecords, records: records, importer: importer, library: library,
            activeSession: activeSession, calendar: calendar, now: clock)
        let service = StatsService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recoveries,
                                   records: personalRecords, userExercises: userExercises, library: library, calendar: calendar,
                                   now: clock)
        environment = StatsEnvironment(
            service: service, train: train, calendar: calendar, now: clock,
            nights: NightDetailService(cache: InMemoryHealthSampleCache(), calendar: calendar, now: clock),
            fitnessAge: FitnessAgeService(
                profiles: profiles, source: ScenarioHealthSource(scenario: .goodNight, now: now, calendar: calendar),
                healthWasRequested: { true }, requestAccess: {}, calendar: calendar, now: clock))
    }

    @Test func loadFillsSnapshot() async {
        let model = StatsModel(environment: environment)
        #expect(model.snapshot == nil && !model.hasLoaded)
        #expect(model.view == .load && model.period == .month)

        await model.load()

        #expect(model.snapshot?.period == .month)
        #expect(model.errorMessage == nil && model.hasLoaded)
        #expect(await workouts.reads == 1)
    }

    @Test func changingPeriodReloads() async {
        let model = StatsModel(environment: environment)
        await model.load()
        #expect(await workouts.reads == 1)

        model.period = .year
        await model.reloadTask?.value

        #expect(model.snapshot?.period == .year)
        #expect(await workouts.reads == 2)
        let reload = model.reloadTask
        model.period = .year
        #expect(model.reloadTask == reload, "Rechoisir la même période ne lance aucune relecture")
        #expect(await workouts.reads == 2)
    }

    /// A session deleted or imported while the stats are being read: the reload request is not lost (#207).
    @Test func loadDuringALoadRereadsOnceAfterIt() async {
        let model = StatsModel(environment: environment)
        await workouts.armGate()
        let first = Task { await model.load() }
        var polls = 0
        while !(await workouts.isSuspended) {
            polls += 1
            guard polls < 10_000 else {
                Issue.record("La lecture ne s'est jamais suspendue")
                await workouts.releaseGate()
                await first.value
                return
            }
            await Task.yield()
        }

        await model.load()
        await model.load()
        #expect(await workouts.reads == 1, "Les appels suivants rendent la main sans lire")
        await workouts.releaseGate()
        await first.value

        #expect(await workouts.reads == 2, "Une seule relecture, après la première")
        #expect(model.errorMessage == nil && model.hasLoaded)
    }

    @Test func changingPeriodDuringALoadReloadsAfterIt() async {
        let model = StatsModel(environment: environment)
        await workouts.armGate()
        let first = Task { await model.load() }
        // Bounded: a regression that never suspends the read must fail, not block the suite.
        var polls = 0
        while !(await workouts.isSuspended) {
            polls += 1
            guard polls < 10_000 else {
                Issue.record("La lecture ne s'est jamais suspendue")
                await workouts.releaseGate()
                await first.value
                return
            }
            await Task.yield()
        }

        // The reload started by this change is ignored by the guard: the read in progress must pick it up.
        model.period = .year
        await workouts.releaseGate()
        await first.value
        await model.reloadTask?.value

        #expect(model.snapshot?.period == .year)
        #expect(await workouts.reads == 2)
        #expect(model.errorMessage == nil && model.hasLoaded)
    }

    /// The December environment, with a year summary that reads its own sessions.
    private func decemberEnvironment(yearWorkouts: ScriptedWorkouts) throws -> StatsEnvironment {
        let calendar = environment.calendar
        let december = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12)))
        var environment = environment
        environment.yearReview = YearReviewService(
            profiles: InMemoryProfileRepository(), programs: InMemoryProgramRepository(), workouts: yearWorkouts,
            recoveries: InMemoryRecoveryRepository(calendar: calendar), userExercises: InMemoryUserExerciseRepository(),
            library: .bundled, calendar: calendar, now: { december })
        return environment
    }

    /// Changing the period only rereads the period figures: the fitness age and the year summary do not depend on it.
    /// A requested reload (changed data) rereads everything.
    @Test func changingPeriodOnlyRereadsThePeriod() async throws {
        let yearWorkouts = ScriptedWorkouts()
        let model = StatsModel(environment: try decemberEnvironment(yearWorkouts: yearWorkouts))
        await model.load()
        let yearReads = await yearWorkouts.reads
        #expect(yearReads > 0)

        model.period = .year
        await model.reloadTask?.value
        #expect(model.snapshot?.period == .year)
        #expect(await yearWorkouts.reads == yearReads)

        await model.load()
        #expect(await yearWorkouts.reads > yearReads)
    }

    /// In December, « Année » chosen while the year summary is being read, after the period read: the cards follow the
    /// pill (#276).
    @Test func changingPeriodDuringTheYearSummaryReloadsAfterIt() async throws {
        let yearWorkouts = ScriptedWorkouts()
        let model = StatsModel(environment: try decemberEnvironment(yearWorkouts: yearWorkouts), period: .quarter)
        await yearWorkouts.armGate()
        let first = Task { await model.load() }
        var polls = 0
        while !(await yearWorkouts.isSuspended) {
            polls += 1
            guard polls < 10_000 else {
                Issue.record("Le bilan de l'année ne s'est jamais suspendu")
                await yearWorkouts.releaseGate()
                await first.value
                return
            }
            await Task.yield()
        }
        #expect(model.snapshot?.period == .quarter && !model.hasLoaded)

        model.period = .year
        await yearWorkouts.releaseGate()
        await first.value
        await model.reloadTask?.value

        #expect(model.snapshot?.period == .year)
        #expect(await workouts.reads == 2)
        #expect(model.errorMessage == nil && model.hasLoaded)
    }

    @Test func failureKeepsLastSnapshotAndShowsError() async {
        let model = StatsModel(environment: environment)
        await model.load()
        await workouts.setFailing(true)

        model.period = .week
        await model.reloadTask?.value

        #expect(model.snapshot?.period == .month, "L'écran garde son dernier état")
        #expect(model.errorMessage == "Pulse n'a pas pu lire tes statistiques.")
        #expect(model.failureCount == 1)
        model.period = .quarter
        await model.reloadTask?.value
        #expect(model.failureCount == 2, "Un échec répété change de nouveau l'état annoncé")

        await workouts.setFailing(false)
        await model.load()
        #expect(model.snapshot?.period == .quarter && model.errorMessage == nil)
    }

    @Test func viewTitlesAreFrench() {
        #expect(StatsView.allCases.map(\.title) == ["Charge", "Biométrie", "Muscles", "Assiduité", "Séances", "Records"])
    }
}

struct StatsTextTests {
    @Test func formatsInFrench() {
        #expect(StatsText.change(StatsComparison(value: 106, previous: 100)) == "+6 %")
        #expect(StatsText.change(StatsComparison(value: 96, previous: 100)) == "\u{2212}4 %")
        #expect(StatsText.change(StatsComparison(value: 5, previous: nil)) == nil)
        #expect(StatsText.change(StatsComparison(value: 5, previous: 0)) == nil)
        #expect(StatsText.change(nil) == nil)
        #expect(StatsText.duration(minutes: 432) == "7 h 12")
        #expect(StatsText.duration(minutes: 45.4) == "45 min")
        #expect(StatsText.raceTime(seconds: 1_471) == "24:31")
        #expect(StatsText.raceTime(seconds: 6_307) == "1:45:07")
        #expect(StatsText.number(91_200) == "91\u{202F}200")
        #expect(StatsText.number(2_140.4) == "2\u{202F}140")
        #expect(StatsText.number(850) == "850")
    }

    @Test func impossibleValuesShowADash() {
        #expect(StatsText.number(.nan) == "\u{2014}")
        #expect(StatsText.duration(minutes: -1) == "\u{2014}")
        #expect(StatsText.raceTime(seconds: .infinity) == "\u{2014}")
    }
}
// swiftlint:enable force_unwrapping
