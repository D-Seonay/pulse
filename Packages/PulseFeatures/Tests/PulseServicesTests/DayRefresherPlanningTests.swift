import Foundation
import PulseDomain
import PulseServices
import Testing

struct DayRefresherPlanningTests {
    @Test func theSnapshotCarriesTheStreakTheWeekAndTheNextSession() async throws {
        let fixture = RefresherFixture(scenario: .goodNight, planning: true)
        try await fixture.adopt()
        _ = await fixture.refresher.refresh(origin: .foreground)

        let snapshot = try #require(await fixture.widgets.published.last)
        #expect(snapshot.week?.count == 7 && snapshot.week?.first?.isToday == true && snapshot.week?.first?.kind == .strength)
        #expect(snapshot.streak == WidgetStreak(weeks: 0, completed: 0, target: 3))
        let next = try #require(snapshot.nextSession)
        #expect(next.kind == .strength && next.date > TestClock.date("2026-11-02T23:59"))
        #expect(snapshot.loadRatio == nil, "Not yet 28 days of history")
    }

    @Test func thePassAppliesTheRulesBeforePlanningTheDay() async throws {
        let fixture = RefresherFixture(scenario: .goodNight, at: "2026-11-05T08:00", planning: true)
        try await fixture.programs.save(RuleFixtures.program())
        try await fixture.profiles.save(UserProfile(restWeekdays: [.sunday], onboardingCompletedAt: RuleFixtures.created,
                                                    activeProgramID: RuleFixtures.programID))
        try await fixture.workouts.save(RuleFixtures.session("2026-11-04T18:00", exercises: ["back-squat-barbell", "leg-press-machine"]))
        let refresh = await fixture.refresher.refresh(origin: .foreground)

        guard case .rest = refresh.plannedDay else {
            Issue.record("Thursday's intervals, the day after the legs were done, must move: \(refresh.plannedDay)")
            return
        }
        let lines = try await fixture.scheduled.days(from: .distantPast, to: .distantFuture)
        #expect(lines.map(\.date) == [TestClock.date("2026-11-05T00:00"), TestClock.date("2026-11-07T00:00")])
    }

    @Test func acceptingTheDeloadLightensTheNextPass() async throws {
        let fixture = RefresherFixture(scenario: .goodNight, planning: true)
        try await fixture.adopt()
        try await fixture.refresher.decideDeload(true)
        #expect(try await fixture.profiles.load()?.deloadWeekStartedAt == fixture.clock.now)

        let refresh = await fixture.refresher.refresh(origin: .foreground)
        #expect(refresh.session.isDeload && refresh.session.title == "Push, décharge")
        #expect(try #require(await fixture.widgets.published.last).isLightened)
    }

    @Test func decliningTheDeloadIsRemembered() async throws {
        let fixture = RefresherFixture(scenario: .goodNight)
        try await fixture.adopt()
        try await fixture.refresher.decideDeload(false)
        let profile = try #require(try await fixture.profiles.load())
        #expect(profile.deloadDeclinedAt == fixture.clock.now && profile.deloadWeekStartedAt == nil)
        #expect(!(await fixture.refresher.refresh(origin: .foreground)).session.isDeload)
    }

    /// The run is suspended at publication: without a shared queue, the swap would write the week during the run. The
    /// next run reads the swap.
    @Test func aSwapWaitsForTheRunningPass() async throws {
        let gate = Gate()
        let fixture = RefresherFixture(scenario: .goodNight, holdingPublishesAt: gate, planning: true)
        try await fixture.adopt()
        let service = try #require(fixture.planningService)

        async let refresh = fixture.refresher.refresh(origin: .foreground)
        await gate.waitForArrival()
        async let swap: Void = service.swap(TestClock.date("2026-11-02T00:00"), TestClock.date("2026-11-03T00:00"))
        try await Task.sleep(for: .milliseconds(100))
        #expect(try await fixture.scheduled.days(from: .distantPast, to: .distantFuture).isEmpty,
                "The swap waits for the end of the pass in progress")

        await gate.open()
        _ = await refresh
        try await swap
        let lines = try await fixture.scheduled.days(from: .distantPast, to: .distantFuture)
        #expect(lines.count == 2 && lines.allSatisfy { $0.moveReason == .user })
        let next = await fixture.refresher.refresh(origin: .foreground)
        guard case .rest = next.plannedDay else {
            Issue.record("The next pass reads the swap: Monday's Push has moved to Tuesday, \(next.plannedDay)")
            return
        }
    }

    /// The swap is suspended at its first write: without a shared queue, the run would read the previous week and publish
    /// during the swap.
    @Test func aPassWaitsForTheRunningSwap() async throws {
        let gate = Gate()
        let fixture = RefresherFixture(scenario: .goodNight, holdingPlanningWritesAt: gate, planning: true)
        try await fixture.adopt()
        let service = try #require(fixture.planningService)

        async let swap: Void = service.swap(TestClock.date("2026-11-02T00:00"), TestClock.date("2026-11-03T00:00"))
        await gate.waitForArrival()
        async let refresh = fixture.refresher.refresh(origin: .foreground)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await fixture.widgets.published.isEmpty, "The pass waits for the end of the swap")

        await gate.open()
        try await swap
        let result = await refresh
        guard case .rest = result.plannedDay else {
            Issue.record("The pass reads the swapped week: Monday's Push has moved to Tuesday, \(result.plannedDay)")
            return
        }
    }
}
