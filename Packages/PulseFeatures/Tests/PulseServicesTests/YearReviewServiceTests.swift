import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Le service du bilan de l'année : la lecture des dépôts, les annonces de Stats et du Profil, et l'âge de forme aux deux bouts.
struct YearReviewServiceTests {
    private let calendar = TestClock.calendar

    private func service(_ repositories: StatsRepositories, now: Date, fitnessAge: FitnessAgeService? = nil) -> YearReviewService {
        YearReviewService(profiles: repositories.profiles, programs: repositories.programs, workouts: repositories.workouts,
                          recoveries: repositories.recoveries, userExercises: repositories.userExercises, library: .bundled,
                          calendar: calendar, now: { now }, fitnessAge: fitnessAge)
    }

    /// Une séance de musculation chaque lundi et jeudi de 2026 jusqu'au `last` exclu.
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
        // La première séance est le lundi 5 janvier : l'année commence en cours de route.
        #expect(december?.year == 2026 && december?.isComplete == false && december?.startsMidYear == true)
        #expect(december?.start == TestClock.date("2026-01-05T00:00"))
        let january = try await service(repositories, now: TestClock.date("2027-01-31T12:00")).statsSummary()
        #expect(january?.year == 2026 && january?.isComplete == true)
        #expect(try await service(repositories, now: TestClock.date("2027-02-01T12:00")).statsSummary() == nil)
        // Le Profil garde l'année finie après janvier.
        #expect(try await service(repositories, now: TestClock.date("2027-06-01T12:00")).profileSummary()?.year == 2026)
    }

    @Test func theProfileFallsBackOnTheCurrentYearWithoutACompleteOne() async throws {
        let repositories = StatsRepositories()
        try await saveTwiceWeekly(in: repositories, until: TestClock.date("2026-04-01T00:00"))
        let summary = try await service(repositories, now: TestClock.date("2026-06-15T12:00")).profileSummary()
        #expect(summary?.year == 2026 && summary?.isComplete == false)
        // Sous le seuil, rien n'est annoncé.
        let empty = StatsRepositories()
        #expect(try await service(empty, now: TestClock.date("2026-12-15T12:00")).profileSummary() == nil)
    }

    @Test func theReviewReadsTheFitnessAgeAtBothEnds() async throws {
        let repositories = StatsRepositories()
        let now = TestClock.date("2026-12-09T12:00")
        try await saveTwiceWeekly(in: repositories, until: now)
        var source = ScenarioHealthSource(scenario: .noData, now: now, calendar: calendar)
        // Hommes : 43,0 est la moyenne à 35 ans, 38,8 à 45 ans ; sexe non précisé, la moyenne des deux courbes.
        source.vo2Max = [TimedSample(date: TestClock.date("2026-03-10T08:00"), value: 36.95),
                         TimedSample(date: TestClock.date("2026-11-20T08:00"), value: 40)]
        let fitnessAge = FitnessAgeService(profiles: repositories.profiles, source: source, healthWasRequested: { true },
                                           requestAccess: {}, calendar: calendar, now: { now })
        let review = try #require(try await service(repositories, now: now, fitnessAge: fitnessAge).review(year: 2026))
        let change = try #require(review.body?.fitnessAge)
        #expect(change.then == FitnessAge(years: 35))
        #expect(change.now.years < change.then.years)

        // La VO2 max jamais demandée : rien n'est lu, la ligne manque (et sans autre mesure, la page Corps aussi).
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
        // Garde-fou en debug, comme `aYearOfSessionsIsFast` : relancer seul quand le Mac est chargé.
        #expect(elapsed < .seconds(1))
    }
}
