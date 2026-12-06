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
        // Femmes : 30,9 est la moyenne à 35 ans, 27,9 à 45 ans.
        source.vo2Max = [sample(30.9, daysAgo: 4), sample(30.9, daysAgo: 30), sample(27.9, daysAgo: 120), sample(27.9, daysAgo: 150)]

        guard case .estimate(let estimate) = try await service(source).reading() else {
            Issue.record("Une mesure récente donne un âge de forme")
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
        // Apple Santé jamais demandé : la demande ouvrira la feuille complète, la carte le dit.
        #expect(try await service(source, healthWasRequested: false).reading() == .needsHealthAccess)
        // La VO2 max déjà demandée : rien à proposer, même si Pulse n'a pas retenu la demande d'accès.
        source.needsVO2MaxRequest = false
        guard case .estimate = try await service(source, healthWasRequested: false).reading() else {
            Issue.record("Un type déjà demandé est lu")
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
            Issue.record("Le scénario complet a des mesures de VO2 max")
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
