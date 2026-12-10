import Foundation
import PulseDomain
import PulseServices
@testable import StatsFeature
import Testing

/// Un dépôt de séances qui compte toutes ses lectures.
private actor CountingReads: WorkoutRepository {
    let inner = InMemoryWorkoutRepository()
    private(set) var reads = 0

    func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        reads += 1
        return try await inner.sessions(from: from, to: to)
    }

    func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] {
        reads += 1
        return try await inner.sessionHeaders(from: from, to: to)
    }

    func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession] {
        reads += 1
        return try await inner.sessions(containing: exercises, from: from, to: to)
    }

    func session(id: UUID) async throws -> WorkoutSession? { try await inner.session(id: id) }
    func save(_ session: WorkoutSession) async throws { try await inner.save(session) }
    func delete(id: UUID) async throws { try await inner.delete(id: id) }

    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        reads += 1
        return try await inner.lastSets(for: exercise, startedBefore: date)
    }

    func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession] {
        reads += 1
        return try await inner.recentSessions(for: exercise, startedBefore: date, limit: limit)
    }

    func completedPulseSessionCount(kind: SessionKind) async throws -> Int {
        try await inner.completedPulseSessionCount(kind: kind)
    }

    func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date? {
        reads += 1
        return try await inner.oldestRecordedStart(before: date, excluding: excluded)
    }
}

/// « Réessayer » sur les bilans (#291) : pendant une lecture, le bouton est désactivé, et plusieurs appuis rapprochés n'en
/// lancent qu'une.
@MainActor
struct ReviewReloadTests {
    private let calendar = YearReviewPreviewSupport.calendar

    private func weekService(_ workouts: CountingReads) -> WeekReviewService {
        WeekReviewService(profiles: InMemoryProfileRepository(), programs: InMemoryProgramRepository(), workouts: workouts,
                          scheduledDays: InMemoryScheduledDayRepository(calendar: calendar),
                          recoveries: InMemoryRecoveryRepository(calendar: calendar),
                          userExercises: InMemoryUserExerciseRepository(), library: .bundled, calendar: calendar,
                          now: { YearReviewPreviewSupport.now })
    }

    private func yearService(_ workouts: CountingReads) -> YearReviewService {
        YearReviewService(profiles: InMemoryProfileRepository(), programs: InMemoryProgramRepository(), workouts: workouts,
                          recoveries: InMemoryRecoveryRepository(calendar: calendar), userExercises: InMemoryUserExerciseRepository(),
                          library: .bundled, calendar: calendar, now: { YearReviewPreviewSupport.now })
    }

    @Test func theWeekReviewReadsOnceForCloseTaps() async {
        let single = CountingReads()
        let once = WeekReviewModel(service: weekService(single), weekStart: YearReviewPreviewSupport.now, calendar: calendar)
        await once.load()
        let readsOfOneLoad = await single.reads

        let workouts = CountingReads()
        let model = WeekReviewModel(service: weekService(workouts), weekStart: YearReviewPreviewSupport.now, calendar: calendar)
        #expect(!model.isLoading)
        async let first: Void = model.load()
        async let second: Void = model.load()
        async let third: Void = model.load()
        _ = await (first, second, third)
        #expect(await workouts.reads == readsOfOneLoad)
        #expect(!model.isLoading)
    }

    @Test func theYearReviewReadsOnceForCloseTaps() async {
        let single = CountingReads()
        let once = YearReviewModel(service: yearService(single), year: 2026, calendar: calendar)
        await once.load()
        let readsOfOneLoad = await single.reads

        let workouts = CountingReads()
        let model = YearReviewModel(service: yearService(workouts), year: 2026, calendar: calendar)
        #expect(!model.isLoading)
        async let first: Void = model.load()
        async let second: Void = model.load()
        _ = await (first, second)
        #expect(await workouts.reads == readsOfOneLoad)
        #expect(!model.isLoading && model.hasLoaded)
    }
}
