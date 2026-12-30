// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
import PulseServices
@testable import SupplementsFeature
import Testing

/// « Prise passée » on the detail screen: the proposed day and time, the day that already has an intake, and the model
/// noting or deleting an intake.
@MainActor
struct SupplementsPastIntakeTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    /// Friday, November 20, 2026, 9:00.
    private let now = DateComponents(calendar: Self.calendar, timeZone: Self.calendar.timeZone, year: 2026, month: 11, day: 20,
                                     hour: 9).date!

    private func date(daysAgo: Int, hour: Int, minute: Int = 0) -> Date {
        let day = Self.calendar.date(byAdding: .day, value: -daysAgo, to: Self.calendar.startOfDay(for: now))!
        return Self.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    private func supplement(timing: SupplementTiming = .fixedTime, minutes: Int? = 8 * 60 + 30,
                            stock: Double? = nil) -> Supplement {
        let created = Self.calendar.date(byAdding: .day, value: -40, to: now)!
        return Supplement(name: "Créatine", form: .powder, dose: 5, unit: .gram, timing: timing, timeOfDayMinutes: minutes,
                          days: .everyDay, stockDoses: stock, order: 0, createdAt: created, updatedAt: created)
    }

    private func intake(_ supplement: Supplement, daysAgo: Int, hour: Int = 8, minute: Int = 4) -> SupplementIntake {
        let takenAt = date(daysAgo: daysAgo, hour: hour, minute: minute)
        return SupplementIntake(supplementID: supplement.id, takenAt: takenAt, dose: supplement.dose, createdAt: takenAt,
                                updatedAt: takenAt)
    }

    private func history(_ supplement: Supplement, takenDaysAgo: [Int]) -> SupplementHistory {
        let days = (0..<30).reversed().map { offset in
            SupplementHistory.Day(date: Self.calendar.date(byAdding: .day, value: -offset,
                                                           to: Self.calendar.startOfDay(for: now))!,
                                  isDue: true,
                                  intake: takenDaysAgo.contains(offset) ? intake(supplement, daysAgo: offset) : nil)
        }
        return SupplementHistory(days: days, intakes: [])
    }

    private func model(_ supplements: [Supplement], intakes: [SupplementIntake] = [])
        -> (SupplementsModel, InMemorySupplementRepository) {
        let now = now
        let repository = InMemorySupplementRepository(supplements: supplements, intakes: intakes)
        let service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(),
                                        profiles: InMemoryProfileRepository(), workouts: InMemoryWorkoutRepository(),
                                        reminders: nil, health: nil, calendar: Self.calendar, now: { now })
        let model = SupplementsModel(environment: SupplementsEnvironment(service: service,
                                                                         notifications: StubNotificationAuthorizer(granted: true),
                                                                         calendar: Self.calendar, now: { now }))
        return (model, repository)
    }

    // MARK: Proposed day

    @Test func proposesTheLastMissedDayAtThePlannedTime() {
        let creatine = supplement()
        // Taken today and yesterday, missed two days ago.
        let proposed = SupplementsModel.proposedPastIntake(for: creatine, history: history(creatine, takenDaysAgo: [0, 1]),
                                                           now: now, calendar: Self.calendar)
        #expect(proposed == date(daysAgo: 2, hour: 8, minute: 30))
    }

    @Test func proposesYesterdayWhenNothingWasMissedOrBeforeTheHistory() {
        let creatine = supplement()
        let allTaken = history(creatine, takenDaysAgo: Array(0..<30))
        #expect(SupplementsModel.proposedPastIntake(for: creatine, history: allTaken, now: now, calendar: Self.calendar)
            == date(daysAgo: 1, hour: 8, minute: 30))
        // Today not taken yet is not a missed day.
        #expect(SupplementsModel.proposedPastIntake(for: creatine, history: history(creatine, takenDaysAgo: Array(1..<30)),
                                                    now: now, calendar: Self.calendar) == date(daysAgo: 1, hour: 8, minute: 30))
        #expect(SupplementsModel.proposedPastIntake(for: creatine, history: nil, now: now, calendar: Self.calendar)
            == date(daysAgo: 1, hour: 8, minute: 30))
    }

    @Test func aSessionSupplementIsProposedAtNoonAndBedtimeAtItsTime() {
        let whey = supplement(timing: .afterWorkout, minutes: nil)
        #expect(SupplementsModel.proposedPastIntake(for: whey, history: nil, now: now, calendar: Self.calendar)
            == date(daysAgo: 1, hour: 12))
        let magnesium = supplement(timing: .bedtime, minutes: 22 * 60 + 45)
        #expect(SupplementsModel.proposedPastIntake(for: magnesium, history: nil, now: now, calendar: Self.calendar)
            == date(daysAgo: 1, hour: 22, minute: 45))
    }

    @Test func theRangeCoversTheThirtyDaysUpToNow() {
        let range = SupplementsModel.pastIntakeRange(now: now, calendar: Self.calendar)
        #expect(range.lowerBound == date(daysAgo: 29, hour: 0))
        #expect(range.upperBound == now)
    }

    @Test func aDayWithAnIntakeIsFoundAndSaysWhen() throws {
        let creatine = supplement()
        let history = history(creatine, takenDaysAgo: [3])
        #expect(SupplementsModel.intake(onDayOf: date(daysAgo: 2, hour: 8), in: history, calendar: Self.calendar) == nil)
        let existing = try #require(SupplementsModel.intake(onDayOf: date(daysAgo: 3, hour: 21), in: history,
                                                            calendar: Self.calendar))
        #expect(SupplementsModel.alreadyTakenText(existing, calendar: Self.calendar) == "Déjà prise ce jour-là, à 8:04.")
    }

    // MARK: Model

    @Test func notingAPastIntakeLowersTheStockAndSaysIt() async throws {
        let creatine = supplement(stock: 10)
        let (model, repository) = model([creatine])
        var spoken: [String] = []
        model.announce = { text, _ in spoken.append(text) }
        await model.load()

        #expect(await model.recordPastIntake(supplementID: creatine.id, at: date(daysAgo: 2, hour: 8, minute: 30)))

        #expect(try await repository.intakes(from: .distantPast, to: .distantFuture).map(\.takenAt)
            == [date(daysAgo: 2, hour: 8, minute: 30)])
        #expect(model.supplement(id: creatine.id)?.stockDoses == 9)
        #expect(model.intakeEdits == 1)
        #expect(model.pastIntakeError == nil)
        #expect(spoken == ["Prise du mercredi 18 novembre notée"])
    }

    @Test func aDayAlreadyTakenIsRefusedWithAMessage() async throws {
        let creatine = supplement()
        let (model, repository) = model([creatine], intakes: [intake(creatine, daysAgo: 2)])
        await model.load()

        #expect(await !model.recordPastIntake(supplementID: creatine.id, at: date(daysAgo: 2, hour: 20)))
        #expect(model.pastIntakeError != nil)
        #expect(model.intakeEdits == 0)
        #expect(try await repository.intakes(from: .distantPast, to: .distantFuture).count == 1)
    }

    @Test func deletingAnIntakeGivesTheDoseBack() async throws {
        let creatine = supplement(stock: 9)
        let old = intake(creatine, daysAgo: 4)
        let (model, repository) = model([creatine], intakes: [old])
        var spoken: [String] = []
        model.announce = { text, _ in spoken.append(text) }
        await model.load()

        await model.deleteIntake(old)

        #expect(try await repository.intakes(from: .distantPast, to: .distantFuture).isEmpty)
        #expect(model.supplement(id: creatine.id)?.stockDoses == 10)
        #expect(model.intakeEdits == 1)
        #expect(spoken == ["Prise supprimée"])
    }
}
// swiftlint:enable force_unwrapping
