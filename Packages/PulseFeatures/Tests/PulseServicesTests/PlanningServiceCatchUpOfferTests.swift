import Foundation
import PulseDomain
import PulseServices
import Testing

struct PlanningServiceCatchUpOfferTests {
    private typealias Fixture = PlanningFixtures
    private let profiles = InMemoryProfileRepository()
    private let programs = InMemoryProgramRepository()
    private let workouts = InMemoryWorkoutRepository()
    private let scheduled = InMemoryScheduledDayRepository(calendar: TestClock.calendar)
    private let clock: MutableClock
    private let service: PlanningService

    init(at now: String = "2026-11-18T12:00") {
        clock = MutableClock(now)
        let clock = clock
        service = PlanningService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduled,
                                  calendar: TestClock.calendar, now: { clock.now })
    }

    private func setUp(restWeekdays: [Weekday] = [.sunday]) async throws {
        try await programs.save(Fixture.program())
        try await profiles.save(UserProfile(restWeekdays: restWeekdays, onboardingCompletedAt: TestClock.date("2026-10-01T08:00"),
                                            activeProgramID: Fixture.programID))
    }

    private func day(_ text: String) -> Date {
        TestClock.date("\(text)T00:00")
    }

    @Test func offerOnTheDayAfterAMissedSession() async throws {
        try await setUp()
        let offer = try #require(try await service.catchUpOffer())
        #expect(offer.missed.name == "Pull")
        #expect(offer.missedDate == day("2026-11-17"))
        #expect(offer.today == day("2026-11-18"))
        #expect(offer.replaces?.name == "Legs")
    }

    @Test func noOfferWhenYesterdayWasDone() async throws {
        try await setUp()
        try await workouts.save(Fixture.session("2026-11-17T18:00"))
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func noOfferWhenTodayIsDone() async throws {
        try await setUp()
        try await workouts.save(Fixture.session("2026-11-18T08:00"))
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func noOfferOnceCaughtUp() async throws {
        try await setUp()
        try await service.catchUp(day("2026-11-17"), on: day("2026-11-18"))
        #expect(try await service.catchUpOffer() == nil)
        let overview = try await service.overview()
        #expect(overview.days[2].routine?.name == "Pull")
    }

    @Test func offerOnARestDay() async throws {
        let test = PlanningServiceCatchUpOfferTests(at: "2026-11-21T10:00")
        try await test.setUp()
        let offer = try #require(try await test.service.catchUpOffer())
        #expect(offer.missed.name == "Push")
        #expect(offer.replaces == nil)
    }

    @Test func noOfferOnAMandatoryRestDay() async throws {
        let test = PlanningServiceCatchUpOfferTests(at: "2026-11-22T10:00")
        try await test.setUp()
        try await test.scheduled.save(Fixture.moved(Fixture.push, on: "2026-11-21", from: nil))
        #expect(try await test.service.catchUpOffer() == nil)
    }

    @Test func noOfferAcrossWeeks() async throws {
        let test = PlanningServiceCatchUpOfferTests(at: "2026-11-23T10:00")
        try await test.setUp(restWeekdays: [])
        try await test.scheduled.save(Fixture.moved(Fixture.push, on: "2026-11-22", from: nil))
        #expect(try await test.service.catchUpOffer() == nil)
    }

    @Test func noOfferBeforeOnboarding() async throws {
        try await programs.save(Fixture.program())
        try await profiles.save(UserProfile(onboardingCompletedAt: TestClock.date("2026-11-18T08:00"),
                                            activeProgramID: Fixture.programID))
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func noOfferBeforeTheProgramWasCreated() async throws {
        var program = Fixture.program()
        program.createdAt = TestClock.date("2026-11-18T08:00")
        try await programs.save(program)
        try await profiles.save(UserProfile(onboardingCompletedAt: Fixture.created, activeProgramID: Fixture.programID))
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func offerOnTheDayOfOnboarding() async throws {
        try await programs.save(Fixture.program())
        try await profiles.save(UserProfile(onboardingCompletedAt: TestClock.date("2026-11-17T08:00"),
                                            activeProgramID: Fixture.programID))
        #expect(try await service.catchUpOffer() != nil)
    }

    @Test func noOfferWhenBothDaysHaveTheSameRoutine() async throws {
        var program = Fixture.program()
        program.weekLayout = [nil, Fixture.push.id, Fixture.push.id, nil, nil, nil, nil]
        try await programs.save(program)
        try await profiles.save(UserProfile(onboardingCompletedAt: Fixture.created, activeProgramID: Fixture.programID))
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func noOfferWithoutProgram() async throws {
        try await profiles.save(UserProfile())
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func userDefaultsDismissalsRemember() {
        let suite = "test.catchUp.\(UUID())"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let first = UserDefaultsCatchUpDismissals(suiteName: suite)
        #expect(!first.isDismissed(day("2026-11-17")))
        first.dismiss(day("2026-11-17"))
        let second = UserDefaultsCatchUpDismissals(suiteName: suite)
        #expect(second.isDismissed(day("2026-11-17")))
        #expect(!second.isDismissed(day("2026-11-18")))
    }

    @Test func inMemoryDismissalsRemember() {
        let dismissals = InMemoryCatchUpDismissals()
        dismissals.dismiss(day("2026-11-17"))
        #expect(dismissals.isDismissed(day("2026-11-17")))
        #expect(!dismissals.isDismissed(day("2026-11-18")))
    }
}
