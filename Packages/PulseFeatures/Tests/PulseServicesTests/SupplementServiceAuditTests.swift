import Foundation
import PulseDomain
import PulseServices
import Testing

/// Les compléments relevés par l'audit (#216, #208) : stock à zéro, prise écrite dans Apple Santé mais non marquée, rappels
/// recalculés hors file.
struct SupplementServiceAuditTests {
    private typealias Fixture = SupplementFixtures
    private let repository: ScriptedSupplementRepository
    private let reminders = HoldingReminderScheduler()
    private let health = StubSupplementHealthWriter()
    private let clock = MutableClock("2026-11-20T09:00")
    private let service: SupplementService

    init() {
        let clock = clock
        repository = ScriptedSupplementRepository()
        service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(),
                                    profiles: InMemoryProfileRepository(), workouts: InMemoryWorkoutRepository(),
                                    reminders: reminders, health: health, calendar: TestClock.calendar, now: { clock.now })
    }

    private func stock(_ id: UUID) async throws -> Double? {
        try await repository.supplements(includeArchived: true).first { $0.id == id }?.stockDoses
    }

    @Test func checkingThenUncheckingAtZeroStockLeavesZero() async throws {
        let creatine = Fixture.supplement(stock: 0)
        try await service.save(creatine)
        #expect(try await service.take(supplementID: creatine.id))
        #expect(try await stock(creatine.id) == 0)
        try await service.untake(supplementID: creatine.id)
        #expect(try await stock(creatine.id) == 0)
    }

    @Test func uncheckingRestoresExactlyWhatTheIntakeTook() async throws {
        let last = Fixture.supplement("Magnésium", stock: 1)
        let half = Fixture.supplement("Zinc", stock: 0.5, order: 1)
        try await service.save(last)
        try await service.save(half)
        try await service.take(supplementID: last.id)
        try await service.take(supplementID: half.id)
        #expect(try await stock(last.id) == 0)
        #expect(try await stock(half.id) == 0)
        try await service.untake(supplementID: last.id)
        try await service.untake(supplementID: half.id)
        #expect(try await stock(last.id) == 1)
        #expect(try await stock(half.id) == 0.5)
        // Une seconde prise repart du stock rendu.
        try await service.take(supplementID: last.id)
        #expect(try await stock(last.id) == 0)
    }

    /// L'écriture Apple Santé réussit, mais la prise ne peut pas être marquée « écrite » : l'échantillon est retiré, la prise
    /// reste enregistrée, et le nouvel essai n'écrit qu'un échantillon.
    @Test func anIntakeWrittenToHealthButNotMarkedNeverWritesTwice() async throws {
        let vitamin = Fixture.supplement("Vitamine D3", unit: .iu, dose: 1_000, health: .vitaminD)
        try await service.save(vitamin)
        // Première sauvegarde de la prise : réussie. Seconde (la marque « écrite ») : refusée.
        await repository.failIntakeSave(number: 2)
        #expect(try await service.take(supplementID: vitamin.id))
        var intakes = try await repository.intakes(from: .distantPast, to: .distantFuture)
        #expect(intakes.count == 1 && !intakes[0].writtenToHealthKit)
        // L'échantillon écrit a été retiré d'Apple Santé.
        #expect(await health.saved.isEmpty)
        #expect(await health.deleted.count == 1)

        await service.retryHealthWrites()
        intakes = try await repository.intakes(from: .distantPast, to: .distantFuture)
        #expect(intakes.count == 1 && intakes[0].writtenToHealthKit)
        let saved = await health.saved
        #expect(saved.count == 1 && saved.keys.first?.uuidString == intakes[0].healthKitUUID)
    }

    /// Un recalcul des rappels qui a lu les prises avant une prise, et poserait ses rappels après elle : par la file, la prise
    /// attend la fin de ce recalcul, et le rappel du complément pris n'est pas reposé.
    @Test func aStaleRescheduleDoesNotBringBackAReminderAlreadyTaken() async throws {
        let creatine = Fixture.supplement(minutes: 20 * 60)
        try await service.save(creatine)
        let today = TestClock.calendar.startOfDay(for: clock.now)
        #expect(await reminders.reminders.contains { $0.supplementID == creatine.id && $0.day == today })

        await repository.holdNextIntakeRead()
        let stale = Task { await service.rescheduleReminders() }
        while await !repository.isHolding { await Task.yield() }
        let take = Task { try await service.take(supplementID: creatine.id) }
        // Hors file, la prise et son recalcul passaient ici, avant que le recalcul retenu ne pose ses rappels périmés.
        for _ in 0..<200 where await repository.intakeCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
        await repository.releaseRead()
        await stale.value
        #expect(try await take.value)
        #expect(await !reminders.reminders.contains { $0.supplementID == creatine.id && $0.day == today })
    }

    /// La pose des notifications ne tient pas la file des prises : un « Pris » touché pendant qu'un recalcul pose ses rappels
    /// est enregistré sans attendre, et les rappels posés en dernier sont ceux d'après la prise.
    @Test func anIntakeDoesNotWaitForRemindersBeingPosted() async throws {
        let creatine = Fixture.supplement(minutes: 20 * 60)
        try await service.save(creatine)
        let today = TestClock.calendar.startOfDay(for: clock.now)
        await reminders.holdNextReplace()
        let slow = Task { await service.rescheduleReminders() }
        while await !reminders.isHolding { await Task.yield() }
        let take = Task { try await service.take(supplementID: creatine.id) }
        for _ in 0..<500 where await repository.intakeCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
        #expect(await repository.intakeCount == 1)
        await reminders.release()
        await slow.value
        #expect(try await take.value)
        #expect(await !reminders.reminders.contains { $0.supplementID == creatine.id && $0.day == today })
    }
}

/// Des rappels en mémoire dont une pose peut être retenue, comme un centre de notifications lent.
private actor HoldingReminderScheduler: SupplementReminderScheduling {
    private(set) var reminders: [SupplementReminder] = []
    private(set) var isHolding = false
    private var holdsNext = false
    private var gate: CheckedContinuation<Void, Never>?

    func holdNextReplace() { holdsNext = true }

    func release() {
        gate?.resume()
        gate = nil
    }

    func replaceSupplementReminders(with reminders: [SupplementReminder]) async {
        if holdsNext {
            holdsNext = false
            isHolding = true
            await withCheckedContinuation { gate = $0 }
            isHolding = false
        }
        self.reminders = reminders
    }
}

/// Un dépôt de compléments en mémoire qui peut refuser la n-ième sauvegarde d'une prise, et retenir une lecture des prises
/// après l'avoir faite (la lecture rend alors l'état d'avant ce qui arrive pendant l'attente).
private actor ScriptedSupplementRepository: SupplementRepository {
    enum Failure: Error { case refused }

    private let inner = InMemorySupplementRepository()
    private var intakeSaves = 0
    private var failingIntakeSave: Int?
    private var holdsNextRead = false
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var isHolding = false
    private(set) var intakeCount = 0

    func failIntakeSave(number: Int) { failingIntakeSave = intakeSaves + number }
    func holdNextIntakeRead() { holdsNextRead = true }

    func releaseRead() {
        gate?.resume()
        gate = nil
    }

    func supplements(includeArchived: Bool) async throws -> [Supplement] { try await inner.supplements(includeArchived: includeArchived) }
    func save(_ supplement: Supplement) async throws { try await inner.save(supplement) }
    func delete(id: UUID) async throws { try await inner.delete(id: id) }

    func intakes(from: Date, to: Date) async throws -> [SupplementIntake] {
        let read = try await inner.intakes(from: from, to: to)
        if holdsNextRead {
            holdsNextRead = false
            isHolding = true
            await withCheckedContinuation { gate = $0 }
            isHolding = false
        }
        return read
    }

    func save(_ intake: SupplementIntake) async throws {
        intakeSaves += 1
        if intakeSaves == failingIntakeSave { throw Failure.refused }
        try await inner.save(intake)
        intakeCount += 1
    }

    func delete(intakeID: UUID) async throws { try await inner.delete(intakeID: intakeID) }
}
