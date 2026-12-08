import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Le bilan de la semaine sur les vingt semaines des Stats (`StatsFixtures`, qui finissent le vendredi 20 novembre 2026) : ses
/// chiffres sont ceux de la vue Stats « 7 jours » lue le dimanche de la semaine.
struct WeekReviewTests {
    private var calendar: Calendar { TestClock.calendar }
    private let directory = ExerciseDirectory(library: .bundled, userExercises: [])

    /// Le dimanche de la semaine `week`, à midi.
    private func sunday(ofWeek week: Int) -> Date {
        StatsFixtures.day(6, ofWeek: week, hour: 12)
    }

    private func service(_ repositories: StatsRepositories, now: Date = StatsFixtures.now,
                         overrides: [ScheduledDay] = []) -> WeekReviewService {
        WeekReviewService(profiles: repositories.profiles, programs: repositories.programs, workouts: repositories.workouts,
                          scheduledDays: InMemoryScheduledDayRepository(overrides, calendar: TestClock.calendar),
                          recoveries: repositories.recoveries, userExercises: repositories.userExercises, library: .bundled,
                          calendar: TestClock.calendar, now: { now }, runEfforts: repositories.runEfforts)
    }

    // MARK: - Concordance avec les Stats

    @Test func numbersMatchTheStatsWeekReadOnSunday() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        let snapshot = try await repositories.service(now: sunday(ofWeek: 19)).snapshot(for: .week)

        #expect(review.weekStart == StatsFixtures.monday(ofWeek: 19))
        #expect(review.tonnageKg == snapshot.load.totals.tonnageKg)
        #expect(review.tonnageKg > 0)
        #expect(review.runMeters == snapshot.load.totals.runMeters)
        #expect(review.runMeters == 8_000)
        #expect(review.workingSets == snapshot.sessions.setTypes.filter { $0.type != .warmup }.reduce(0) { $0 + $1.sets })
        #expect(review.muscleWeights == snapshot.muscles.weights)
        #expect(review.sleepMinutes == snapshot.biometry.sleepMinutes?.value)
        #expect(review.score == snapshot.biometry.score)
        #expect(review.runRecords == snapshot.records.runs.filter(\.isNew))
    }

    @Test func sessionsDoneAgainstThePlannedWeek() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        #expect(review.strength == WeekReviewTally(done: 4, planned: 4))
        #expect(review.run == WeekReviewTally(done: 1, planned: 1))
        // 4 séances de 19 séries de travail (20 séries, dont un échauffement).
        #expect(review.workingSets == 4 * 19)
        #expect(review.tone == .complete)
        #expect(!review.isInProgress)
    }

    @Test func topGroupsAreTheThreeMostWorked() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        #expect(review.topGroups.count == WeekReview.topGroupCount)
        #expect(review.topGroups.map(\.sets) == review.topGroups.map(\.sets).sorted(by: >))
        let total = review.muscleWeights.filter { MuscleGroup($0.key) == review.topGroups[0].group }.values.reduce(0, +)
        #expect(review.topGroups[0].sets == total)
    }

    /// Chaque semaine, les charges montent : les séances de la semaine battent des records, comptés comme dans `RecordBook`.
    @Test func recordsBeatenDuringTheWeek() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        let sessions = try await repositories.workouts.sessions(from: .distantPast, to: .distantFuture)
        let start = StatsFixtures.monday(ofWeek: 19)
        let end = StatsFixtures.monday(ofWeek: 20)
        let expected = RecordBook.compute(sessions: sessions.filter { $0.kind == .strength }, loadKind: directory.loadKind(of:),
                                          now: StatsFixtures.now).sessionRecords.filter { start <= $0.date && $0.date < end }
        #expect(review.recordCount == expected.count)
        #expect(review.recordCount > 0)
        #expect(review.records.allSatisfy { start <= $0.date && $0.date < end })
        #expect(review.totalRecords == review.recordCount + review.runRecords.count)
    }

    @Test func scoreChangeComparesWithThePreviousWeek() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        let score = try #require(review.score)
        let previous = try #require(score.previous)
        #expect(review.scoreChange == score.value - previous)
    }

    // MARK: - Semaine vide

    /// La 12e semaine n'a aucune séance : le bilan est calme, sans chiffre de volume.
    @Test func emptyWeekIsQuiet() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: StatsFixtures.missedWeek))
        #expect(review.sessionsDone == 0)
        #expect(review.sessionsPlanned == 5)
        #expect(review.tone == .quiet)
        #expect(review.tonnageKg == 0)
        #expect(review.topGroups.isEmpty)
        #expect(review.recordCount == 0)
    }

    @Test func toneRules() {
        #expect(WeekReview.tone(done: 0, planned: 0) == .quiet)
        #expect(WeekReview.tone(done: 0, planned: 4) == .quiet)
        #expect(WeekReview.tone(done: 1, planned: 4) == .quiet)
        #expect(WeekReview.tone(done: 1, planned: 2) == .steady)
        #expect(WeekReview.tone(done: 3, planned: 4) == .steady)
        #expect(WeekReview.tone(done: 2, planned: 0) == .steady)
        #expect(WeekReview.tone(done: 4, planned: 4) == .complete)
        #expect(WeekReview.tone(done: 5, planned: 4) == .complete)
    }

    // MARK: - Semaine suivante

    @Test func nextWeekListsThePlannedSessions() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        let next = try #require(review.nextWeek)
        #expect(next.weekStart == StatsFixtures.monday(ofWeek: 20))
        #expect(next.days.map(\.name) == ["Push", "Pull", "Legs", "Push", "Endurance"])
        #expect(next.days.map(\.kind) == [.strength, .strength, .strength, .strength, .run])
        #expect(next.deload == nil)
    }

    @Test func oldReviewHasNoNextWeek() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let review = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 17))
        #expect(review.nextWeek == nil)
    }

    @Test func movedSessionsFollowThePlanning() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let tuesday = StatsFixtures.day(1, ofWeek: 20, hour: 0)
        let rest = ScheduledDay(date: tuesday, programID: try await repositories.profiles.load()?.activeProgramID, title: "Repos",
                                kind: .rest, status: .planned, moveReason: .user, createdAt: tuesday, updatedAt: tuesday)
        let review = try await service(repositories, overrides: [rest]).review(weekStart: StatsFixtures.monday(ofWeek: 19))
        #expect(review.nextWeek?.days.map(\.name) == ["Push", "Legs", "Push", "Endurance"])
    }

    /// Une décharge acceptée le dimanche court toute la semaine suivante.
    @Test func acceptedDeloadIsPlannedForNextWeek() throws {
        let sundayEvening = StatsFixtures.day(6, ofWeek: 19, hour: 19)
        let profile = UserProfile(deloadWeekStartedAt: StatsFixtures.day(6, ofWeek: 19, hour: 9))
        let input = WeekReviewInput(profile: profile, program: nil, sessions: [], recoveries: [], directory: directory)
        let review = WeekReview.make(input, weekStart: StatsFixtures.monday(ofWeek: 19), now: sundayEvening, calendar: calendar)
        let until = Deload.windowEnd(from: StatsFixtures.day(6, ofWeek: 19, hour: 9), calendar: calendar)
        #expect(review.nextWeek?.deload == .planned(until: until))
        #expect(review.isInProgress)
    }

    /// Acceptée un mercredi, la décharge finit le dimanche : la semaine suivante n'en a pas.
    @Test func deloadEndingThisWeekIsNotPlanned() throws {
        let sundayEvening = StatsFixtures.day(6, ofWeek: 19, hour: 19)
        let profile = UserProfile(deloadWeekStartedAt: StatsFixtures.day(2, ofWeek: 19, hour: 9))
        let input = WeekReviewInput(profile: profile, program: nil, sessions: [], recoveries: [], directory: directory)
        let review = WeekReview.make(input, weekStart: StatsFixtures.monday(ofWeek: 19), now: sundayEvening, calendar: calendar)
        #expect(review.nextWeek?.deload == nil)
    }

    /// La semaine de décharge d'un bloc qui tombe la semaine suivante est annoncée, sans décision de l'utilisateur (#247).
    @Test func blockDeloadWeekIsPlannedForNextWeek() throws {
        let sundayEvening = StatsFixtures.day(6, ofWeek: 19, hour: 19)
        var program = StatsFixtures.program()
        program.block = TrainingBlock(weeks: 4, startingWeekOf: StatsFixtures.monday(ofWeek: 17), calendar: calendar)
        let input = WeekReviewInput(profile: UserProfile(), program: program, sessions: [], recoveries: [], directory: directory)
        let review = WeekReview.make(input, weekStart: StatsFixtures.monday(ofWeek: 19), now: sundayEvening, calendar: calendar)
        let deloadWeek = try #require(program.block?.deloadWeek(calendar: calendar))
        #expect(deloadWeek.start == StatsFixtures.monday(ofWeek: 20))
        #expect(review.nextWeek?.deload == .planned(until: deloadWeek.end))
    }

    // MARK: - Bilans passés

    @Test func recentReviewsAreTheEightLastWeeks() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let reviews = try await service(repositories).recentReviews()
        #expect(reviews.count == WeekReviewService.recentCount)
        #expect(reviews.first?.weekStart == StatsFixtures.monday(ofWeek: 19))
        #expect(reviews.last?.weekStart == StatsFixtures.monday(ofWeek: 12))
        let single = try await service(repositories).review(weekStart: StatsFixtures.monday(ofWeek: 15))
        #expect(reviews.first { $0.weekStart == StatsFixtures.monday(ofWeek: 15) } == single)
    }

    /// Un historique de deux semaines n'a que deux bilans : rien à dire des semaines d'avant.
    @Test func recentReviewsStartWithTheHistory() async throws {
        let repositories = StatsRepositories()
        try await repositories.profiles.save(UserProfile(onboardingCompletedAt: StatsFixtures.day(2, ofWeek: 18)))
        let reviews = try await service(repositories).recentReviews()
        #expect(reviews.map(\.weekStart) == [StatsFixtures.monday(ofWeek: 19), StatsFixtures.monday(ofWeek: 18)])
        #expect(reviews.allSatisfy { $0.tone == .quiet })
    }

    @Test func noHistoryNoReview() async throws {
        let reviews = try await service(StatsRepositories()).recentReviews()
        #expect(reviews.isEmpty)
    }
}

/// Les semaines des bilans : la semaine qui se termine, la liste des semaines passées et l'entrée de l'accueil.
struct WeekReviewCalendarTests {
    private var calendar: Calendar { TestClock.calendar }

    @Test func endingWeekIsTheCurrentOneOnSunday() {
        let monday = TestClock.date("2026-11-16T00:00")
        #expect(WeekReviewCalendar.endingWeek(now: TestClock.date("2026-11-22T19:00"), calendar: calendar) == monday)
        #expect(WeekReviewCalendar.endingWeek(now: TestClock.date("2026-11-23T08:00"), calendar: calendar) == monday)
        #expect(WeekReviewCalendar.endingWeek(now: TestClock.date("2026-11-25T08:00"), calendar: calendar) == monday)
    }

    @Test func recentWeeksGoBackwardsByWeek() {
        let weeks = WeekReviewCalendar.recentWeeks(count: 8, now: TestClock.date("2026-11-22T19:00"), calendar: calendar)
        #expect(weeks.count == 8)
        #expect(weeks.first == TestClock.date("2026-11-16T00:00"))
        #expect(weeks.last == TestClock.date("2026-09-28T00:00"))
    }

    /// Le passage à l'heure d'hiver (25 octobre 2026) ne décale pas les lundis.
    @Test func recentWeeksStayOnMondaysAcrossTheClockChange() {
        let weeks = WeekReviewCalendar.recentWeeks(count: 8, now: TestClock.date("2026-11-22T19:00"), calendar: calendar)
        #expect(weeks.allSatisfy { calendar.component(.weekday, from: $0) == 2 && calendar.component(.hour, from: $0) == 0 })
    }

    @Test func homeEntryFromSundayEveningToMonday() {
        let monday = TestClock.date("2026-11-16T00:00")
        #expect(WeekReviewCalendar.homeEntryWeek(now: TestClock.date("2026-11-22T17:59"), calendar: calendar) == nil)
        #expect(WeekReviewCalendar.homeEntryWeek(now: TestClock.date("2026-11-22T18:00"), calendar: calendar) == monday)
        #expect(WeekReviewCalendar.homeEntryWeek(now: TestClock.date("2026-11-23T23:30"), calendar: calendar) == monday)
        #expect(WeekReviewCalendar.homeEntryWeek(now: TestClock.date("2026-11-24T08:00"), calendar: calendar) == nil)
        #expect(WeekReviewCalendar.homeEntryWeek(now: TestClock.date("2026-11-21T20:00"), calendar: calendar) == nil)
    }
}

/// Le rappel du dimanche : son réglage par appareil, l'autorisation et la planification.
struct WeekReviewRemindersTests {
    private let store = InMemoryWeekReviewReminderStore()
    private let scheduler = StubWeekReviewReminderScheduler()
    private let authorizer = StubNotificationAuthorizer(granted: true)

    private func reminders() -> WeekReviewReminders {
        WeekReviewReminders(store: store, scheduler: scheduler, notifications: authorizer)
    }

    @Test func onByDefaultOnSundayAtSeven() async {
        await reminders().reschedule()
        let reminder = await scheduler.reminder
        #expect(reminder?.weekday == 1)
        #expect(reminder?.hour == 19)
        #expect(reminder?.minute == 0)
        #expect(reminder?.title == "Bilan de la semaine")
        #expect(reminder?.body == "Ta semaine est prête : séances, sommeil, records")
    }

    @Test func turningOffRemovesTheReminder() async {
        await reminders().setEnabled(false)
        #expect(await scheduler.reminder == nil)
        #expect(await scheduler.replaceCount == 1)
        #expect(!store.settings.enabled)
        #expect(await authorizer.requestCount == 0)
    }

    @Test func turningOnAsksForAuthorization() async {
        store.save(WeekReviewReminderSettings(enabled: false))
        await reminders().setEnabled(true)
        #expect(await authorizer.requestCount == 1)
        #expect(await scheduler.reminder != nil)
    }

    @Test func chosenTimeIsKept() async {
        await reminders().setMinutes(20 * 60 + 30)
        #expect(store.settings.minutes == 20 * 60 + 30)
        #expect(await scheduler.reminder?.hour == 20)
        #expect(await scheduler.reminder?.minute == 30)
    }

    @Test func defaultsStoreRoundTrip() throws {
        let suite = "fr.seonay.pulse.tests.week-review-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let stored = UserDefaultsWeekReviewReminderStore(suiteName: suite)
        #expect(stored.settings == WeekReviewReminderSettings())
        stored.save(WeekReviewReminderSettings(enabled: false, minutes: 17 * 60))
        #expect(UserDefaultsWeekReviewReminderStore(suiteName: suite).settings
            == WeekReviewReminderSettings(enabled: false, minutes: 17 * 60))
    }

    @Test func choicesCoverSundayEvening() {
        #expect(WeekReviewReminderSettings.choices.first == 16 * 60)
        #expect(WeekReviewReminderSettings.choices.last == 22 * 60)
        #expect(WeekReviewReminderSettings.choices.contains(WeekReviewReminderSettings.defaultMinutes))
    }
}
