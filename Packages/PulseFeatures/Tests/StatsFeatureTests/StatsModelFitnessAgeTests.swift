import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
@testable import StatsFeature
import Testing

/// A source whose VO2 max was never requested, until the request goes through.
private actor PendingFitnessSource: HealthFitnessSource {
    private var requested = false
    private(set) var requests = 0
    private(set) var reads = 0
    private let samples: [TimedSample]

    init(samples: [TimedSample]) {
        self.samples = samples
    }

    func grant() {
        requests += 1
        requested = true
    }

    func needsVO2MaxAuthorization() async -> Bool { !requested }

    func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample] {
        reads += 1
        return samples.filter { $0.date >= from && $0.date <= to }
    }
}

/// A source that is unreadable on the first read (locked iPhone, Health unavailable), readable afterwards.
private actor FlakyFitnessSource: HealthFitnessSource {
    private struct Unreadable: Error {}
    private var failsNext = true

    func needsVO2MaxAuthorization() async -> Bool { false }

    func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample] {
        if failsNext {
            failsNext = false
            throw Unreadable()
        }
        return []
    }
}

extension StatsModelTests {
    private struct Refused: Error {}

    /// With no previous value, the failed card offers « Réessayer » (#291): the reread clears the failure.
    @Test func retryingTheFitnessAgeReadsItAgain() async {
        let model = model(source: FlakyFitnessSource())
        await model.load()
        #expect(model.fitnessAge == nil && model.fitnessAgeFailed)
        await model.retryFitnessAge()
        #expect(model.fitnessAge == .noMeasurement && !model.fitnessAgeFailed)
    }

    private func model(source: any HealthFitnessSource, requestAccess: @escaping @Sendable () async throws -> Void = {}) -> StatsModel {
        var environment = environment
        environment.fitnessAge = FitnessAgeService(profiles: InMemoryProfileRepository(), source: source, healthWasRequested: { true },
                                                   requestAccess: requestAccess, calendar: environment.calendar, now: environment.now)
        return StatsModel(environment: environment)
    }

    @Test func loadReadsTheFitnessAgeWithTheRest() async {
        let model = StatsModel(environment: environment)
        #expect(model.fitnessAge == nil && !model.fitnessAgeFailed)

        await model.load()

        // The full scenario: 46.5 mL/kg/min over 90 days, without a profile (average of the two curves: 20 years or less).
        guard case .estimate(let estimate) = model.fitnessAge else {
            Issue.record("The full scenario gives a fitness age")
            return
        }
        #expect(estimate.vo2Max == 46.5 && estimate.sex == .unspecified)
        #expect(estimate.age == FitnessAge(years: 20, bound: .lower))
        #expect(!model.fitnessAgeFailed)
    }

    @Test func aTypeNeverRequestedWaitsForTheButton() async {
        let now = environment.now()
        let source = PendingFitnessSource(samples: [TimedSample(date: now.addingTimeInterval(-86_400), value: 36.95)])
        let model = model(source: source, requestAccess: { await source.grant() })

        await model.load()
        // Reading the tab asks for nothing and reads nothing.
        #expect(model.fitnessAge == .needsAuthorization)
        #expect(await source.requests == 0)
        #expect(await source.reads == 0)

        await model.authorizeFitnessAge()
        #expect(await source.requests == 1)
        guard case .estimate(let estimate) = model.fitnessAge else {
            Issue.record("Once the request is done, the card is reloaded")
            return
        }
        #expect(estimate.age == FitnessAge(years: 35))
        #expect(!model.isAuthorizingFitnessAge && !model.fitnessAgeFailed)
    }

    @Test func aRefusedRequestKeepsTheButtonAndSaysSo() async {
        let source = PendingFitnessSource(samples: [])
        let model = model(source: source, requestAccess: { throw Refused() })
        await model.load()

        await model.authorizeFitnessAge()

        #expect(model.fitnessAge == .needsAuthorization && model.fitnessAgeFailed)
    }

    @Test func aFailedReadOnlyTouchesTheCard() async {
        let model = model(source: UnavailableHealthSource())

        await model.load()

        #expect(model.snapshot != nil && model.errorMessage == nil && model.hasLoaded)
        #expect(model.fitnessAge == nil && model.fitnessAgeFailed)
    }

    @Test func withoutMeasureTheCardSaysWhatToDo() async {
        let model = model(source: ScenarioHealthSource(scenario: .noData, now: environment.now(), calendar: environment.calendar))
        await model.load()
        #expect(model.fitnessAge == .noMeasurement && !model.fitnessAgeFailed)
    }
}
