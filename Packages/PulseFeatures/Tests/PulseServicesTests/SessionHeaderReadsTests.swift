import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// #214 : le passage du jour ne lit plus les séries de tout l'historique. Chaque test compare le nouveau chemin (en-têtes,
/// fenêtres bornées) à l'ancien calcul, refait ici sur les séances entières : le résultat affiché est le même.
struct SessionHeaderReadsTests {
    private typealias Fixture = PlanningFixtures
    private let profiles = InMemoryProfileRepository()
    private let programs = InMemoryProgramRepository()
    private let stored = InMemoryWorkoutRepository()
    private let workouts: ReadCountingWorkoutRepository
    private let scheduled = InMemoryScheduledDayRepository(calendar: TestClock.calendar)
    private let calendar = TestClock.calendar
    private let now = TestClock.date("2026-11-18T12:00")
    private let service: PlanningService

    init() {
        let now = now
        workouts = ReadCountingWorkoutRepository(inner: stored)
        service = PlanningService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduled,
                                  calendar: TestClock.calendar, now: { now })
    }

    /// Huit semaines d'historique avec des séries et des records, une course, une séance d'Apple Santé plus ancienne que
    /// l'onboarding, une séance abandonnée et la semaine en cours.
    private func seed() async throws -> [WorkoutSession] {
        try await programs.save(Fixture.program())
        try await profiles.save(UserProfile(restWeekdays: [.sunday], onboardingCompletedAt: TestClock.date("2026-10-01T08:00"),
                                            activeProgramID: Fixture.programID))
        var sessions = [Fixture.session("2026-09-01T18:00", kind: .ride, source: .appleHealth),
                        Fixture.session("2026-09-20T18:00", record: true),
                        Fixture.session("2026-11-12T07:00", kind: .run),
                        Fixture.session("2026-11-13T18:00", status: .abandoned, record: true),
                        Fixture.session("2026-11-16T18:00", record: true), Fixture.session("2026-11-17T18:00", kind: .run)]
        for week in 0..<6 {
            for day in ["05", "06", "08"] where week < 5 {
                let start = TestClock.date("2026-10-\(day)T18:00").addingTimeInterval(Double(week) * 7 * 86_400)
                var session = Fixture.session("2026-10-05T18:00", record: true)
                session.id = UUID()
                session.startedAt = start
                session.endedAt = start.addingTimeInterval(3_600)
                session.durationMinutes = 60
                session.overallRPE = 7
                sessions.append(session)
            }
        }
        for session in sessions { try await stored.save(session) }
        return try await stored.sessions(from: .distantPast, to: .distantFuture)
    }

    /// L'aperçu tel que l'ancien chemin le calculait : tout depuis les séances entières de tout l'historique.
    private func legacyOverview(_ all: [WorkoutSession]) async throws -> PlanningOverview {
        let (profile, program) = try await service.profileAndProgram()
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
        let overrides = try await scheduled.days(from: weekStart, to: weekEnd)
        let sessions = all.filter { $0.startedAt < weekEnd }
        let historyStart = ([profile?.onboardingCompletedAt] + [sessions.first?.startedAt]).compactMap { $0 }.min()
        let context = ScheduleContext(program: program, overrides: overrides, sessions: sessions.filter { $0.startedAt >= weekStart },
                                      restWeekdays: profile?.restWeekdays ?? [], calendar: calendar)
        return PlanningOverview(
            profile: profile, program: program, days: WeekSchedule.days(weekStart: weekStart, context: context, now: now),
            streak: WeekStreak.summary(sessions: sessions, target: WeekStreak.target(program: program, profile: profile),
                                       historyStart: historyStart, now: now, calendar: calendar),
            hasUserMoves: false, historyStart: historyStart,
            loadHistoryStart: TrainingLoad.historyStart(sessions: sessions, onboardingCompletedAt: profile?.onboardingCompletedAt))
    }

    @Test func overviewIsUnchangedAndReadsSetsOnlyForTheWeek() async throws {
        let all = try await seed()
        let overview = try await service.overview()
        #expect(overview == (try await legacyOverview(all)))
        // Les séances de la semaine gardent leurs séries, que l'écran du planning lit.
        #expect(overview.days.flatMap(\.sessions).contains { !$0.sets.isEmpty })
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        #expect(await workouts.fullReads.allSatisfy { $0.from >= weekStart })
        #expect(await workouts.headerReads.map(\.from) == [.distantPast])
    }

    @Test func widgetPlanningIsUnchangedAndReadsNoSetOutsideTheWeek() async throws {
        let all = try await seed()
        let legacy = try await legacyOverview(all)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -28, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let ratio = TrainingLoad.acwr(sessions: all.filter { $0.startedAt >= start && $0.startedAt < end },
                                      historyStart: legacy.loadHistoryStart, now: now, calendar: calendar)?.ratio
        let expected = WidgetPlanning.make(overview: legacy, loadRatio: ratio, now: now, calendar: calendar)

        let planning = try await service.widgetPlanning()
        #expect(planning == expected)
        #expect(ratio != nil)
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        #expect(await workouts.fullReads.allSatisfy { $0.from >= weekStart })
    }

    /// Les calculs de la série et de la charge ne lisent pas les séries : en-têtes et séances entières donnent le même résultat.
    @Test func streakAndLoadIgnoreTheSets() async throws {
        let all = try await seed()
        let headers = all.map(\.header)
        #expect(headers != all)
        #expect(WeekStreak.summary(sessions: headers, target: 3, historyStart: all.first?.startedAt, now: now, calendar: calendar)
            == WeekStreak.summary(sessions: all, target: 3, historyStart: all.first?.startedAt, now: now, calendar: calendar))
        #expect(TrainingLoad.historyStart(sessions: headers, onboardingCompletedAt: nil)
            == TrainingLoad.historyStart(sessions: all, onboardingCompletedAt: nil))
        #expect(TrainingLoad.acwr(sessions: headers, historyStart: all.first?.startedAt, now: now, calendar: calendar)
            == TrainingLoad.acwr(sessions: all, historyStart: all.first?.startedAt, now: now, calendar: calendar))
    }

    /// Le dépôt sans doublons rend, en en-têtes, les séances qu'il rend entières, sans leurs séries.
    @Test func deduplicatedHeadersMatchDeduplicatedSessions() async throws {
        _ = try await seed()
        // Une course de la montre qui double la course Pulse du 17 : masquée des deux lectures.
        var watch = Fixture.session("2026-11-17T18:01", kind: .run, source: .appleHealth)
        watch.healthKitUUID = UUID().uuidString
        try await stored.save(watch)
        let deduplicated = DeduplicatingWorkoutRepository(base: workouts)
        for (from, to) in [(Date.distantPast, Date.distantFuture), (TestClock.date("2026-11-16T00:00"), now)] {
            let full = try await deduplicated.sessions(from: from, to: to)
            await workouts.reset()
            #expect(try await deduplicated.sessionHeaders(from: from, to: to) == full.map(\.header))
            #expect(await workouts.fullReads.isEmpty)
        }
    }

    /// Le cache des meilleurs segments se remplit pareil, sans lire une seule série.
    @Test func runBestEffortsReadHeadersOnly() async throws {
        _ = try await seed()
        var run = Fixture.session("2026-11-10T07:00", kind: .run)
        run.distanceMeters = 6_000
        try await stored.save(run)
        func refresh(_ repository: any WorkoutRepository) async -> [UUID: RunBestEfforts] {
            let store = InMemoryRunBestEffortStore()
            await RunBestEffortIndex(workouts: repository, tracks: InMemoryRunTrackRepository(), store: store).refresh(now: now)
            return await store.all()
        }
        let viaHeaders = await refresh(workouts)
        #expect(await workouts.fullReads.isEmpty)
        #expect(await workouts.headerReads.count == 1)
        #expect(viaHeaders == (await refresh(FullReadsOnly(inner: stored))))
        #expect(viaHeaders[run.id] != nil)
    }
}

/// L'ancien chemin : un dépôt dont la lecture « en-têtes » rend les séances entières.
private struct FullReadsOnly: WorkoutRepository {
    let inner: InMemoryWorkoutRepository

    func sessions(from: Date, to: Date) async throws -> [WorkoutSession] { try await inner.sessions(from: from, to: to) }
    func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] { try await inner.sessions(from: from, to: to) }
    func session(id: UUID) async throws -> WorkoutSession? { try await inner.session(id: id) }
    func save(_ session: WorkoutSession) async throws { try await inner.save(session) }
    func delete(id: UUID) async throws { try await inner.delete(id: id) }
    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        try await inner.lastSets(for: exercise, startedBefore: date)
    }
}
