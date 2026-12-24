import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// The year review service: reading the repositories, the Stats and Profile announcements, and the fitness age at both ends.
struct YearReviewServiceTests {
    private let calendar = TestClock.calendar

    private func service(_ repositories: StatsRepositories, now: Date, fitnessAge: FitnessAgeService? = nil) -> YearReviewService {
        YearReviewService(profiles: repositories.profiles, programs: repositories.programs, workouts: repositories.workouts,
                          recoveries: repositories.recoveries, userExercises: repositories.userExercises, library: .bundled,
                          calendar: calendar, now: { now }, fitnessAge: fitnessAge)
    }

    /// A strength session every Monday and Thursday of 2026 up to `last`, excluded.
    private func saveTwiceWeekly(in repositories: StatsRepositories, until last: Date) async throws {
        var monday = TestClock.date("2026-01-05T18:00")
        var week = 1
        while monday < last {
            for offset in [0, 3] {
                guard let day = calendar.date(byAdding: .day, value: offset, to: monday), day < last else { continue }
                try await repositories.workouts.save(StatsFixtures.strengthSession(StatsFixtures.push, title: "Push", start: day,
                                                                                   week: week))
            }
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: monday) else { break }
            monday = next
            week += 1
        }
    }

    @Test func theStatsCardFollowsTheWindowAndTheThreshold() async throws {
        let repositories = StatsRepositories()
        try await saveTwiceWeekly(in: repositories, until: TestClock.date("2026-11-30T00:00"))
        #expect(try await service(repositories, now: TestClock.date("2026-11-30T12:00")).statsSummary() == nil)
        let december = try await service(repositories, now: TestClock.date("2026-12-01T12:00")).statsSummary()
        // The first session is on Monday, January 5: the year starts partway through.
        #expect(december?.year == 2026 && december?.isComplete == false && december?.startsMidYear == true)
        #expect(december?.start == TestClock.date("2026-01-05T00:00"))
        let january = try await service(repositories, now: TestClock.date("2027-01-31T12:00")).statsSummary()
        #expect(january?.year == 2026 && january?.isComplete == true)
        #expect(try await service(repositories, now: TestClock.date("2027-02-01T12:00")).statsSummary() == nil)
        // The Profile keeps the finished year after January.
        #expect(try await service(repositories, now: TestClock.date("2027-06-01T12:00")).profileSummary()?.year == 2026)
    }

    @Test func theProfileFallsBackOnTheCurrentYearWithoutACompleteOne() async throws {
        let repositories = StatsRepositories()
        try await saveTwiceWeekly(in: repositories, until: TestClock.date("2026-04-01T00:00"))
        let summary = try await service(repositories, now: TestClock.date("2026-06-15T12:00")).profileSummary()
        #expect(summary?.year == 2026 && summary?.isComplete == false)
        // Under the threshold, nothing is announced.
        let empty = StatsRepositories()
        #expect(try await service(empty, now: TestClock.date("2026-12-15T12:00")).profileSummary() == nil)
    }

    @Test func theReviewReadsTheFitnessAgeAtBothEnds() async throws {
        let repositories = StatsRepositories()
        let now = TestClock.date("2026-12-09T12:00")
        try await saveTwiceWeekly(in: repositories, until: now)
        var source = ScenarioHealthSource(scenario: .noData, now: now, calendar: calendar)
        // Men: 43.0 is the average at 35, 38.8 at 45; sex unspecified, the average of the two curves.
        source.vo2Max = [TimedSample(date: TestClock.date("2026-03-10T08:00"), value: 36.95),
                         TimedSample(date: TestClock.date("2026-11-20T08:00"), value: 40)]
        let fitnessAge = FitnessAgeService(profiles: repositories.profiles, source: source, healthWasRequested: { true },
                                           requestAccess: {}, calendar: calendar, now: { now })
        let review = try #require(try await service(repositories, now: now, fitnessAge: fitnessAge).review(year: 2026))
        let change = try #require(review.body?.fitnessAge)
        #expect(change.then == FitnessAge(years: 35))
        #expect(change.now.years < change.then.years)

        // VO2 max never requested: nothing is read, the row is missing (and with no other measure, the Body page too).
        source.needsVO2MaxRequest = true
        let unauthorized = FitnessAgeService(profiles: repositories.profiles, source: source, healthWasRequested: { true },
                                             requestAccess: {}, calendar: calendar, now: { now })
        let without = try #require(try await service(repositories, now: now, fitnessAge: unauthorized).review(year: 2026))
        #expect(without.body == nil)
    }

    @Test func aYearOfSessionsGivesAQuickReview() async throws {
        let repositories = StatsRepositories()
        let plan = [StatsFixtures.push, StatsFixtures.pull, StatsFixtures.legs, StatsFixtures.push, StatsFixtures.legs]
        var monday = TestClock.date("2026-01-05T07:00")
        for week in 1...50 {
            for (offset, lifts) in plan.enumerated() {
                let day = calendar.date(byAdding: .day, value: offset, to: monday) ?? monday
                try await repositories.workouts.save(StatsFixtures.strengthSession(lifts, title: "Séance", start: day, week: week))
            }
            monday = calendar.date(byAdding: .weekOfYear, value: 1, to: monday) ?? monday
        }
        let service = service(repositories, now: TestClock.date("2026-12-28T12:00"))

        let clock = ContinuousClock()
        var review: YearReview?
        let elapsed = try await clock.measure { review = try await service.review(year: 2026) }

        #expect(review?.sessions == 250)
        // Debug safeguard, like `aYearOfSessionsIsFast`: rerun alone when the Mac is under load.
        #expect(elapsed < .seconds(1))
    }
}
