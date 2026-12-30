import Foundation
import PulseDomain
import PulseServices
import Testing

/// An intake noted afterwards from the detail screen (a forgotten day), and an intake deleted from « Dernières prises ».
struct SupplementPastIntakeTests {
    private typealias Fixture = SupplementFixtures
    private let repository = InMemorySupplementRepository()
    private let health = StubSupplementHealthWriter()
    private let reminders = StubSupplementReminderScheduler()
    private let clock = MutableClock("2026-11-20T09:00")
    private let service: SupplementService

    init() {
        let clock = clock
        service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(),
                                    profiles: InMemoryProfileRepository(), workouts: InMemoryWorkoutRepository(),
                                    reminders: reminders, health: health, calendar: TestClock.calendar, now: { clock.now })
    }

    private func allIntakes() async throws -> [SupplementIntake] {
        try await repository.intakes(from: .distantPast, to: .distantFuture)
    }

    private func stock(_ id: UUID) async throws -> Double? {
        try await repository.supplements(includeArchived: true).first { $0.id == id }?.stockDoses
    }

    @Test func aPastIntakeKeepsItsTimeLowersTheStockAndGoesToHealthAtThatTime() async throws {
        let vitamin = Fixture.supplement("Vitamine D3", unit: .iu, dose: 1_000, stock: 10, health: .vitaminD)
        try await service.save(vitamin)
        let yesterday = TestClock.date("2026-11-19T08:15")

        #expect(try await service.take(supplementID: vitamin.id, at: yesterday))

        let intakes = try await allIntakes()
        #expect(intakes.map(\.takenAt) == [yesterday])
        #expect(intakes.first?.createdAt == clock.now)
        #expect(try await stock(vitamin.id) == 9)
        #expect(await health.saved.values.map(\.date) == [yesterday])
        // Yesterday's intake does not check today.
        #expect(try await service.overview().takenCount == 0)
    }

    @Test func aDayAlreadyTakenIsNotTakenTwice() async throws {
        let creatine = Fixture.supplement(stock: 10)
        try await service.save(creatine)
        try await service.take(supplementID: creatine.id, at: TestClock.date("2026-11-18T08:00"))

        #expect(try await !service.take(supplementID: creatine.id, at: TestClock.date("2026-11-18T21:00")))
        #expect(try await allIntakes().count == 1)
        #expect(try await stock(creatine.id) == 9)
    }

    @Test func noIntakeInTheFutureOrBeforeTheThirtyDays() async throws {
        let creatine = Fixture.supplement()
        try await service.save(creatine)

        #expect(try await !service.take(supplementID: creatine.id, at: TestClock.date("2026-11-20T09:30")))
        #expect(try await !service.take(supplementID: creatine.id, at: TestClock.date("2026-10-21T23:00")))
        // The oldest day of the 30 shown on the detail screen.
        #expect(try await service.take(supplementID: creatine.id, at: TestClock.date("2026-10-22T07:00")))
        // Earlier today counts for today.
        #expect(try await service.take(supplementID: creatine.id, at: TestClock.date("2026-11-20T07:30")))
        #expect(try await service.overview().takenCount == 1)
    }

    @Test func deletingAnIntakeRestoresTheStockAndRemovesTheSample() async throws {
        let caffeine = Fixture.supplement("Caféine", unit: .mg, dose: 200, stock: 5, health: .caffeine)
        try await service.save(caffeine)
        try await service.take(supplementID: caffeine.id, at: TestClock.date("2026-11-17T08:00"))
        try await service.take(supplementID: caffeine.id)
        let old = try #require(try await allIntakes().first { $0.takenAt == TestClock.date("2026-11-17T08:00") })
        let sample = try #require(old.healthKitUUID.flatMap(UUID.init(uuidString:)))

        try await service.deleteIntake(id: old.id)

        #expect(try await allIntakes().map(\.takenAt) == [clock.now])
        #expect(try await stock(caffeine.id) == 4)
        #expect(await health.deleted == [sample])
        // Deleting again does nothing.
        try await service.deleteIntake(id: old.id)
        #expect(try await stock(caffeine.id) == 4)
    }

    @Test func deletingTodaysIntakeBringsBackTodaysReminder() async throws {
        let creatine = Fixture.supplement(minutes: 20 * 60)
        try await service.save(creatine)
        try await service.take(supplementID: creatine.id)
        #expect(await reminders.reminders.first?.fireDate == TestClock.date("2026-11-21T20:00"))
        let today = try #require(try await allIntakes().first)

        try await service.deleteIntake(id: today.id)

        #expect(try await service.overview().takenCount == 0)
        #expect(await reminders.reminders.first?.fireDate == TestClock.date("2026-11-20T20:00"))
    }
}
