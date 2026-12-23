import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

struct FitnessAgeServiceTests {
    private let now = TestClock.date("2026-12-06T12:00")
    private let profiles = InMemoryProfileRepository()

    private func service(_ source: any HealthFitnessSource, healthWasRequested: Bool = true,
                         requestAccess: @escaping @Sendable () async throws -> Void = {}) -> FitnessAgeService {
        let now = now
        return FitnessAgeService(profiles: profiles, source: source, healthWasRequested: { healthWasRequested },
                                 requestAccess: requestAccess, calendar: TestClock.calendar, now: { now })
    }

    private func source(_ scenario: HealthScenario = .noData) -> ScenarioHealthSource {
        ScenarioHealthSource(scenario: scenario, now: now, calendar: TestClock.calendar)
    }

    private func sample(_ value: Double, daysAgo: Int) -> TimedSample {
        TimedSample(date: TestClock.calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now, value: value)
    }

    @Test func theEstimateUsesTheSexAndBirthDateOfTheProfile() async throws {
        try await profiles.save(UserProfile(sex: .female, birthDate: TestClock.date("1990-03-14T00:00"), createdAt: now, updatedAt: now))
        var source = source()
        // Women: 30.9 is the average at age 35, 27.9 at age 45.
        source.vo2Max = [sample(30.9, daysAgo: 4), sample(30.9, daysAgo: 30), sample(27.9, daysAgo: 120), sample(27.9, daysAgo: 150)]

        guard case .estimate(let estimate) = try await service(source).reading() else {
            Issue.record("A recent measurement gives a fitness age")
            return
        }
        #expect(estimate.age == FitnessAge(years: 35))
        #expect(estimate.chronologicalAge == 36 && estimate.gap == -1)
        #expect(estimate.change == -10)
        #expect(estimate.measuredAt == sample(0, daysAgo: 4).date)
    }

    @Test func withoutProfileTheSexIsUnspecifiedAndTheAgeStandsAlone() async throws {
        var source = source()
        source.vo2Max = [sample(36.95, daysAgo: 4)]
        let reading = try await service(source).reading()
        #expect(reading == .estimate(FitnessAgeEstimate(age: FitnessAge(years: 35), sex: .unspecified, vo2Max: 36.95,
                                                        measuredAt: sample(0, daysAgo: 4).date, sampleCount: 1)))
    }

    @Test func onlyTheLast180DaysAreRead() async throws {
        var source = source()
        source.vo2Max = [sample(43, daysAgo: 200), sample(43, daysAgo: 95)]
        #expect(try await service(source).reading() == .noMeasurement)
        #expect(try await service(self.source()).reading() == .noMeasurement)
    }

    @Test func aTypeNeverRequestedAsksBeforeReading() async throws {
        var source = source()
        source.vo2Max = [sample(43, daysAgo: 2)]
        source.needsVO2MaxRequest = true
        #expect(try await service(source).reading() == .needsAuthorization)
        // Apple Health never requested: the request will open the full sheet, the card says so.
        #expect(try await service(source, healthWasRequested: false).reading() == .needsHealthAccess)
        // VO2 max already requested: nothing to offer, even if Pulse did not remember the access request.
        source.needsVO2MaxRequest = false
        guard case .estimate = try await service(source, healthWasRequested: false).reading() else {
            Issue.record("A type already requested is read")
            return
        }
    }

    @Test func authorizeGoesThroughTheAccessRequest() async throws {
        let counter = Counter()
        let service = service(source(), requestAccess: { await counter.increment() })
        try await service.authorize()
        #expect(await counter.value == 1)
    }

    @Test func aFailedReadIsThrown() async {
        await #expect(throws: UnavailableHealthSource.Failure.unavailable) {
            _ = try await service(UnavailableHealthSource()).reading()
        }
    }

    @Test func fullScenariosCarryAVO2MaxHistory() async throws {
        try await profiles.save(UserProfile(sex: .male, birthDate: TestClock.date("1998-03-14T00:00"), createdAt: now, updatedAt: now))
        guard case .estimate(let estimate) = try await service(source(.goodNight)).reading() else {
            Issue.record("The full scenario has VO2 max measurements")
            return
        }
        #expect(estimate.age == FitnessAge(years: 27))
        #expect(estimate.gap == -1 && estimate.change == -2)
        #expect(try await service(source(.threeNights)).reading() == .noMeasurement)
    }
}

private actor Counter {
    private(set) var value = 0

    func increment() {
        value += 1
    }
}
