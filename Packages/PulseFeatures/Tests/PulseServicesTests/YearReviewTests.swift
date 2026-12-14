import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Le bilan de l'année (« Ton année avec Pulse ») : les fonctions pures de `YearReview` et le calendrier des annonces.
struct YearReviewTests {
    private let calendar = TestClock.calendar
    private let directory = ExerciseDirectory(library: .bundled, userExercises: [])
    /// Le 9 décembre 2026 : l'année 2026 est en cours.
    private let december = TestClock.date("2026-12-09T12:00")

    private func strength(_ text: String, week: Int = 1, lifts: [StatsLift] = StatsFixtures.push) -> WorkoutSession {
        StatsFixtures.strengthSession(lifts, title: "Push", start: TestClock.date(text), week: week)
    }

    private func make(_ sessions: [WorkoutSession], year: Int = 2026, recoveries: [DailyRecovery] = [], now: Date? = nil,
                      fitnessAge: YearFitnessAgeChange? = nil) -> YearReview? {
        YearReview.make(year: year, sessions: sessions, recoveries: recoveries, directory: directory, weeklyTarget: 2,
                        fitnessAge: fitnessAge, now: now ?? december, calendar: calendar)
    }

    /// Une séance de musculation le lundi de chaque semaine, à partir de la semaine du `first`, `count` fois.
    private func weekly(from first: String, count: Int, lifts: [StatsLift] = StatsFixtures.push) -> [WorkoutSession] {
        let start = TestClock.date(first)
        return (0..<count).compactMap { index in
            calendar.date(byAdding: .weekOfYear, value: index, to: start).map {
                StatsFixtures.strengthSession(lifts, title: "Push", start: $0, week: index + 1)
            }
        }
    }

    // MARK: - Calendrier

    @Test func theStatsCardShowsInDecemberAndJanuaryOnly() {
        #expect(YearReviewCalendar.statsYear(now: TestClock.date("2026-11-30T23:59"), calendar: calendar) == nil)
        #expect(YearReviewCalendar.statsYear(now: TestClock.date("2026-12-01T00:00"), calendar: calendar) == 2026)
        #expect(YearReviewCalendar.statsYear(now: TestClock.date("2026-12-31T23:59"), calendar: calendar) == 2026)
        #expect(YearReviewCalendar.statsYear(now: TestClock.date("2027-01-01T00:00"), calendar: calendar) == 2026)
        #expect(YearReviewCalendar.statsYear(now: TestClock.date("2027-01-31T23:59"), calendar: calendar) == 2026)
        #expect(YearReviewCalendar.statsYear(now: TestClock.date("2027-02-01T00:00"), calendar: calendar) == nil)
    }

    @Test func theProfileRowPrefersTheLastCompleteYearOutsideTheWindow() {
        #expect(YearReviewCalendar.profileYears(now: TestClock.date("2026-12-01T08:00"), calendar: calendar) == [2026])
        #expect(YearReviewCalendar.profileYears(now: TestClock.date("2027-01-15T08:00"), calendar: calendar) == [2026])
        #expect(YearReviewCalendar.profileYears(now: TestClock.date("2027-06-15T08:00"), calendar: calendar) == [2026, 2027])
    }

    /// Un iPhone en calendrier bouddhiste ou japonais dit « Ton année 2026 », pas 2569 ni 8 (#291) : l'année du bilan est
    /// grégorienne, dans le fuseau du calendrier de l'iPhone.
    @Test func theYearIsGregorianWhateverTheCalendarOfTheIPhone() {
        for identifier in [Calendar.Identifier.buddhist, .japanese] {
            var other = Calendar(identifier: identifier)
            other.timeZone = calendar.timeZone
            #expect(YearReviewCalendar.statsYear(now: TestClock.date("2026-12-10T08:00"), calendar: other) == 2026)
            #expect(YearReviewCalendar.profileYears(now: TestClock.date("2027-06-15T08:00"), calendar: other) == [2026, 2027])
            #expect(YearReviewCalendar.interval(year: 2026, calendar: other)
                == DateInterval(start: TestClock.date("2026-01-01T00:00"), end: TestClock.date("2027-01-01T00:00")))
        }
    }

    // MARK: - Seuil et période

    @Test func anEmptyYearHasNoReview() {
        #expect(make([]) == nil)
        #expect(YearReview.summary(year: 2026, sessions: [], now: december, calendar: calendar) == nil)
    }

    @Test func fewerThanFiveSessionsHideTheReview() {
        let four = weekly(from: "2026-03-02T18:00", count: 4)
        #expect(make(four) == nil)
        // Un abandon ne compte pas.
        var abandoned = strength("2026-04-06T18:00")
        abandoned.status = .abandoned
        #expect(make(four + [abandoned]) == nil)
        #expect(make(four + [strength("2026-04-06T18:00")])?.sessions == 5)
    }

    @Test func aUserWhoStartedMidYearGetsAnHonestPeriod() throws {
        let review = try #require(make(weekly(from: "2026-11-24T18:00", count: 3) + [strength("2026-11-26T18:00"),
                                                                                  strength("2026-12-03T18:00")]))
        #expect(review.startsMidYear)
        #expect(review.start == TestClock.date("2026-11-24T00:00"))
        #expect(review.end == TestClock.date("2026-12-09T00:00"))
        #expect(!review.isComplete)
        // La grille part de la semaine du 24 novembre : 6 colonnes jusqu'à celle du 28 décembre, les jours d'avant vides.
        #expect(review.regularity.weeks.count == 6)
        #expect(review.regularity.weeks[0][0].level == nil)
        #expect(review.regularity.weeks[0][1].level != nil)
    }

    @Test func historyBeforeTheYearMakesItAFullYear() throws {
        let sessions = [strength("2025-06-02T18:00")] + weekly(from: "2026-11-02T18:00", count: 5)
        let review = try #require(make(sessions, now: TestClock.date("2027-01-10T12:00")))
        #expect(!review.startsMidYear)
        #expect(review.start == TestClock.date("2026-01-01T00:00"))
        #expect(review.end == TestClock.date("2026-12-31T00:00"))
        #expect(review.isComplete)
        // Du lundi 29 décembre 2025 au lundi 28 décembre 2026 : 53 colonnes.
        #expect(review.regularity.weeks.count == 53)
        #expect(review.regularity.weeks[0].prefix(3).allSatisfy { $0.level == nil })
        #expect(review.regularity.weeks[0][3].level == 0)
    }

    /// Le 31 décembre à 23 h 30 appartient à 2026, le 1er janvier à 0 h 30 à 2027, à l'heure de Paris comme dans Stats.
    @Test func theYearBoundaryFollowsTheCalendarTimeZone() throws {
        let sessions = weekly(from: "2026-11-30T18:00", count: 4)
            + [strength("2026-12-31T23:30"), strength("2027-01-01T00:30")]
        let now = TestClock.date("2027-01-05T12:00")
        let review = try #require(make(sessions, now: now))
        #expect(review.sessions == 5)
        #expect(YearReview.summary(year: 2027, sessions: sessions, now: now, calendar: calendar) == nil)
        let summary = try #require(YearReview.summary(year: 2026, sessions: sessions, now: now, calendar: calendar))
        #expect(summary.sessions == 5 && summary.isComplete)
    }

    @Test func aFutureYearHasNoSummary() {
        let sessions = weekly(from: "2026-03-02T18:00", count: 10)
        #expect(YearReview.summary(year: 2027, sessions: sessions, now: december, calendar: calendar) == nil)
    }

    // MARK: - Pages

    @Test func aRunsOnlyUserSkipsRecordsAndMuscles() throws {
        let runs = (0..<6).map { StatsFixtures.run(start: TestClock.date("2026-0\($0 + 3)-07T10:00")) }
        let review = try #require(make(runs))
        #expect(review.volume == YearVolume(tonnageKg: 0, runMeters: 48_000, rideMeters: 0))
        #expect(review.records == nil)
        #expect(review.muscles.isEmpty)
        #expect(review.minutes == 6 * 45)
        #expect(review.pages == [.intro, .volume, .regularity, .closing])
    }

    @Test func aStrengthOnlyUserHasVolumeRecordsAndMuscles() throws {
        let review = try #require(make(weekly(from: "2026-02-02T18:00", count: 10)))
        let volume = try #require(review.volume)
        #expect(volume.tonnageKg > 0 && volume.runMeters == 0 && volume.rideMeters == 0)
        #expect(review.muscles.count == 3)
        #expect(review.muscles.map(\.sets) == review.muscles.map(\.sets).sorted(by: >))
        let records = try #require(review.records)
        #expect(records.beaten > 0)
        #expect(review.pages == [.intro, .volume, .regularity, .records, .muscles, .closing])
        #expect(review.minutes == 10 * 60)
    }

    @Test func aRideCountsAsASessionAndAVolumeButNotForTheStreak() throws {
        let rides = (0..<5).map { StatsFixtures.ride(start: TestClock.date("2026-0\($0 + 3)-07T10:00")) }
        let review = try #require(make(rides))
        #expect(review.volume?.rideMeters == 90_000)
        #expect(review.regularity.bestStreak == nil)
        #expect(review.regularity.trainedDays == 5)
    }

    // MARK: - Records

    /// Le progrès part du meilleur 1RM d'avant le premier record de l'année : celui de l'an d'avant pour le développé couché,
    /// celui de la première séance de l'année pour le squat, découvert en mars. Un exercice fait une seule fois n'a ni record
    /// battu ni progrès.
    @Test func recordGainsStartFromTheBestBeforeTheFirstRecordOfTheYear() throws {
        let bench = [StatsLift(id: "bench-press-barbell", name: "Développé couché", startKg: 80, weeklyKg: 2.5, reps: 5)]
        let squat = [StatsLift(id: "back-squat-barbell", name: "Squat", startKg: 100, weeklyKg: 5, reps: 5)]
        let deadlift = [StatsLift(id: "deadlift-barbell", name: "Soulevé de terre", startKg: 140, weeklyKg: 0, reps: 5)]
        let before = [StatsFixtures.strengthSession(bench, title: "A", start: TestClock.date("2025-10-06T18:00"), week: 0)]
        let year = weekly(from: "2026-03-02T18:00", count: 3, lifts: bench) + weekly(from: "2026-03-04T18:00", count: 3, lifts: squat)
            + [StatsFixtures.strengthSession(deadlift, title: "B", start: TestClock.date("2026-03-06T18:00"), week: 1)]
        let review = try #require(make(before + year))
        let records = try #require(review.records)
        // Développé couché : 3 séances qui battent l'an d'avant ; squat : ses 2e et 3e séances battent la 1re.
        #expect(records.beaten == 5)
        #expect(records.gains.map(\.exercise) == [.content(id: "back-squat-barbell"), .content(id: "bench-press-barbell")])
        #expect(records.gains.allSatisfy { !$0.name.isEmpty })
        let squatGain = try #require(records.gains.first)
        #expect(squatGain.fromKg == OneRepMax.brzycki(weightKg: 105, reps: 5))
        #expect(squatGain.toKg == OneRepMax.brzycki(weightKg: 115, reps: 5))
        let benchGain = try #require(records.gains.last)
        #expect(benchGain.fromKg == OneRepMax.brzycki(weightKg: 80, reps: 5))
        #expect(benchGain.toKg == OneRepMax.brzycki(weightKg: 87.5, reps: 5))
    }

    /// Comme le nombre de séances, les records de l'année ne viennent que des séances terminées : une séance abandonnée ne
    /// compte ni ses records battus ni son progrès (#282).
    @Test func anAbandonedSessionAddsNoRecord() throws {
        let bench = [StatsLift(id: "bench-press-barbell", name: "Développé couché", startKg: 80, weeklyKg: 2.5, reps: 5)]
        let completed = weekly(from: "2026-03-02T18:00", count: 5, lifts: bench)
        let reference = try #require(make(completed)?.records)
        #expect(reference.beaten == 4)
        var abandoned = StatsFixtures.strengthSession(bench, title: "Push", start: TestClock.date("2026-06-01T18:00"), week: 20)
        abandoned.status = .abandoned

        let review = try #require(make(completed + [abandoned]))
        #expect(review.sessions == 5)
        let records = try #require(review.records)
        #expect(records.beaten == reference.beaten)
        #expect(records.gains == reference.gains)
    }

    @Test func theThreeBiggestGainsComeFirst() throws {
        let lifts = [
            StatsLift(id: "bench-press-barbell", name: "Développé couché", startKg: 80, weeklyKg: 1, reps: 5),
            StatsLift(id: "back-squat-barbell", name: "Squat", startKg: 100, weeklyKg: 4, reps: 5),
            StatsLift(id: "deadlift-barbell", name: "Soulevé de terre", startKg: 120, weeklyKg: 3, reps: 5),
            StatsLift(id: "overhead-press-barbell", name: "Développé militaire", startKg: 40, weeklyKg: 2, reps: 5)
        ]
        let before = StatsFixtures.strengthSession(lifts, title: "A", start: TestClock.date("2025-12-01T18:00"), week: 0)
        let review = try #require(make([before] + weekly(from: "2026-01-05T18:00", count: 6, lifts: lifts)))
        let gains = try #require(review.records).gains
        #expect(gains.map(\.exercise) == [.content(id: "back-squat-barbell"), .content(id: "deadlift-barbell"),
                                          .content(id: "overhead-press-barbell")])
        #expect(gains.allSatisfy { $0.gainKg > 0 })
    }

    // MARK: - Régularité

    @Test func theBestStreakAndMonthStayInsideTheYear() throws {
        // Deux séances par semaine (l'objectif) pendant 6 semaines en mars-avril, puis une seule en mai.
        let pairs = weekly(from: "2026-03-02T18:00", count: 6) + weekly(from: "2026-03-04T18:00", count: 6)
        let review = try #require(make(pairs + [strength("2026-05-04T18:00")]))
        #expect(review.regularity.bestStreak?.weeks == 6)
        #expect(review.regularity.bestStreak?.firstWeek == TestClock.date("2026-03-02T00:00"))
        #expect(review.regularity.bestMonth == YearMonth(month: TestClock.date("2026-03-01T00:00"), trainedDays: 9))
        #expect(review.regularity.trainedDays == 13)
        let levels = review.regularity.weeks.joined().compactMap(\.level)
        #expect(levels.filter { $0 > 0 }.count == 13)
    }

    /// Sur un iPhone en calendrier hégirien ou hébreu, le meilleur mois et la régularité restent en mois et semaines
    /// grégoriens : « mars », pas un mois hégirien à cheval sur février et mars (#291).
    @Test func theBestMonthIsGregorianWhateverTheCalendarOfTheIPhone() throws {
        let pairs = weekly(from: "2026-03-02T18:00", count: 6) + weekly(from: "2026-03-04T18:00", count: 6)
        let expected = try #require(make(pairs + [strength("2026-05-04T18:00")]))
        for identifier in [Calendar.Identifier.islamicUmmAlQura, .hebrew] {
            var other = Calendar(identifier: identifier)
            other.timeZone = calendar.timeZone
            other.firstWeekday = calendar.firstWeekday
            other.minimumDaysInFirstWeek = calendar.minimumDaysInFirstWeek
            let review = try #require(YearReview.make(year: 2026, sessions: pairs + [strength("2026-05-04T18:00")], recoveries: [],
                                                      directory: directory, weeklyTarget: 2, fitnessAge: nil, now: december,
                                                      calendar: other))
            #expect(review.regularity.bestMonth == expected.regularity.bestMonth)
            #expect(review.regularity.weeks.count == expected.regularity.weeks.count)
            #expect(review.start == expected.start && review.end == expected.end)
        }
    }

    // MARK: - Corps

    private func recovery(_ text: String, resting: Double?, hrv: Double?, estimated: Bool = false) -> DailyRecovery {
        let day = TestClock.date(text)
        return DailyRecovery(day: day, score: 70, category: .normal, isEstimated: estimated, sdnnMs: hrv, restingHeartRate: resting,
                             calibration: .ready, createdAt: day, updatedAt: day)
    }

    @Test func withoutHealthDataTheBodyPageIsSkipped() throws {
        let review = try #require(make(weekly(from: "2026-02-02T18:00", count: 6)))
        #expect(review.body == nil)
        #expect(!review.pages.contains(.body))
    }

    @Test func theBodyComparesTheFirstAndLastMeasuredMonths() throws {
        var nights: [DailyRecovery] = []
        for day in 1...10 {
            let padded = day < 10 ? "0\(day)" : "\(day)"
            nights.append(recovery("2026-02-\(padded)T00:00", resting: 60, hrv: 40))
            nights.append(recovery("2026-11-\(padded)T00:00", resting: 54, hrv: 50))
            // Une nuit estimée par check-in n'a pas de mesure ; une nuit isolée en mars ne fait pas un mois.
            nights.append(recovery("2026-05-\(padded)T00:00", resting: 99, hrv: 99, estimated: true))
        }
        nights.append(recovery("2026-12-02T00:00", resting: 70, hrv: 20))
        let review = try #require(make(weekly(from: "2026-02-02T18:00", count: 6), recoveries: nights))
        let body = try #require(review.body)
        #expect(body.restingHeartRate == YearBodyChange(firstMonth: TestClock.date("2026-02-01T00:00"), first: 60,
                                                        lastMonth: TestClock.date("2026-11-01T00:00"), last: 54))
        #expect(body.hrv?.first == 40 && body.hrv?.last == 50)
        #expect(body.fitnessAge == nil)
        #expect(review.pages.contains(.body))
    }

    @Test func aSingleMeasuredMonthIsNotAChange() throws {
        let nights = (1...9).map { recovery("2026-11-0\($0)T00:00", resting: 55, hrv: nil) }
        let review = try #require(make(weekly(from: "2026-02-02T18:00", count: 6), recoveries: nights))
        #expect(review.body == nil)
    }

    @Test func theFitnessAgeNeedsTwoSeparateWindows() throws {
        let start = TestClock.date("2026-01-01T00:00")
        let dates = try #require(YearReview.fitnessAgeDates(start: start, end: TestClock.date("2026-12-09T00:00"), calendar: calendar))
        #expect(dates.then == TestClock.date("2026-04-01T00:00"))
        #expect(dates.now == TestClock.date("2026-12-10T00:00").addingTimeInterval(-1))
        // Depuis le 24 novembre : une seule fenêtre, pas de comparaison.
        #expect(YearReview.fitnessAgeDates(start: TestClock.date("2026-11-24T00:00"), end: TestClock.date("2026-12-09T00:00"),
                                           calendar: calendar) == nil)
    }
}
