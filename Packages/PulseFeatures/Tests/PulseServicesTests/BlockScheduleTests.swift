import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Les semaines d'un bloc face à la décharge anticipée (#247) : la décharge prévue s'applique d'elle-même, une décharge
/// anticipée acceptée l'emporte, et une décharge anticipée faite moins de 10 jours avant rend la semaine prévue normale.
struct BlockScheduleTests {
    private typealias Fix = LiveFixtures
    private let calendar = TestClock.calendar
    /// Un bloc de 6 semaines à partir du lundi 2 novembre 2026 : décharge du 7 au 13 décembre.
    private let block = TrainingBlock(weeks: 6, startDayKey: "2026-11-02")
    private let day = Fix.day([Fix.exercise(Fix.bench, order: 0, sets: 4, rpe: 8, rest: 120),
                               Fix.exercise(Fix.pecDeck, order: 1, sets: 3, rpe: 8.5, rest: 60)])

    private func profile(accepted: String? = nil, declined: String? = nil) -> UserProfile {
        UserProfile(deloadWeekStartedAt: accepted.map(TestClock.date), deloadDeclinedAt: declined.map(TestClock.date))
    }

    @Test func todayFollowsTheWeeksOfTheBlock() throws {
        #expect(BlockSchedule.today(block: block, profile: nil, now: TestClock.date("2026-11-01T10:00"), calendar: calendar) == nil)
        let third = try #require(BlockSchedule.today(block: block, profile: nil, now: TestClock.date("2026-11-18T10:00"),
                                                     calendar: calendar))
        #expect(third.week.number == 3 && third.week.phase == .accumulation && !third.isIntensification)
        let fifth = try #require(BlockSchedule.today(block: block, profile: nil, now: TestClock.date("2026-12-04T10:00"),
                                                     calendar: calendar))
        #expect(fifth.isIntensification)
        let sixth = try #require(BlockSchedule.today(block: block, profile: nil, now: TestClock.date("2026-12-13T21:00"),
                                                     calendar: calendar))
        #expect(sixth.isPlannedDeload)
        #expect(BlockSchedule.today(block: block, profile: nil, now: TestClock.date("2026-12-14T08:00"), calendar: calendar) == nil,
                "Le bloc fini ne recommence pas")
        #expect(BlockSchedule.today(block: nil, profile: nil, now: TestClock.date("2026-11-18T10:00"), calendar: calendar) == nil)
    }

    @Test func thePlannedDeloadAppliesWithoutAnOffer() {
        let now = TestClock.date("2026-12-09T10:00")
        #expect(Deload.status(profile: profile(), block: block, now: now, calendar: calendar)
            == .planned(since: TestClock.date("2026-12-07T00:00"), until: TestClock.date("2026-12-14T00:00")))
        #expect(Deload.status(profile: profile(), block: block, now: now, calendar: calendar).isActive)
        // Un refus de la proposition n'empêche pas la décharge prévue.
        #expect(Deload.status(profile: profile(declined: "2026-12-08T08:00"), block: block, now: now, calendar: calendar)
            == .planned(since: TestClock.date("2026-12-07T00:00"), until: TestClock.date("2026-12-14T00:00")))
        // Sans bloc, rien ne change.
        #expect(Deload.status(profile: profile(), block: nil, now: now, calendar: calendar) == .none)
        #expect(Deload.status(profile: profile(), block: block, now: TestClock.date("2026-12-02T10:00"), calendar: calendar) == .none)
    }

    @Test func anAcceptedEarlyDeloadWinsWhileItsWindowRuns() {
        // Acceptée pendant l'intensification : la décharge anticipée court jusqu'au dimanche.
        let status = Deload.status(profile: profile(accepted: "2026-12-02T08:00"), block: block,
                                   now: TestClock.date("2026-12-03T10:00"), calendar: calendar)
        #expect(status == .active(since: TestClock.date("2026-12-02T08:00"), until: TestClock.date("2026-12-07T00:00")))
    }

    @Test func anEarlyDeloadLessThanTenDaysBeforeMakesThePlannedWeekNormal() throws {
        let now = TestClock.date("2026-12-09T10:00")
        // 1er décembre : 6 jours avant la semaine de décharge prévue.
        let recent = profile(accepted: "2026-12-01T08:00")
        #expect(Deload.status(profile: recent, block: block, now: now, calendar: calendar) == .none)
        let today = try #require(BlockSchedule.today(block: block, profile: recent, now: now, calendar: calendar))
        #expect(today.week.phase == .deload && today.plannedDeloadSkipped && !today.isPlannedDeload)
        // 26 novembre : 11 jours avant, la décharge prévue a lieu.
        let older = profile(accepted: "2026-11-26T08:00")
        #expect(Deload.status(profile: older, block: block, now: now, calendar: calendar).isActive)
        #expect(BlockSchedule.today(block: block, profile: older, now: now, calendar: calendar)?.plannedDeloadSkipped == false)
    }

    /// Une décharge anticipée ne remplace la semaine prévue que si elle a duré au moins 5 jours de calendrier, du jour
    /// d'acceptation au dimanche (#274) : mardi (6 jours) et mercredi (5) la remplacent, jeudi (4), vendredi (3) et samedi (2)
    /// non.
    @Test func onlyAnEarlyDeloadOfFiveDaysOrMoreReplacesThePlannedWeek() throws {
        let now = TestClock.date("2026-12-09T10:00")
        for (accepted, replaces) in [("2026-12-01T08:00", true), ("2026-12-02T08:00", true), ("2026-12-03T08:00", false),
                                     ("2026-12-04T08:00", false), ("2026-12-05T08:00", false), ("2026-11-27T08:00", false)] {
            let early = profile(accepted: accepted)
            let today = try #require(BlockSchedule.today(block: block, profile: early, now: now, calendar: calendar))
            #expect(today.plannedDeloadSkipped == replaces, "Acceptée le \(accepted)")
            #expect(Deload.status(profile: early, block: block, now: now, calendar: calendar).isActive == !replaces,
                    "Acceptée le \(accepted)")
        }
    }

    @Test func earlyDeloadDaysRunFromTheAcceptanceDayToSunday() {
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-12-01T08:00"), calendar: calendar) == 6)
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-12-04T08:00"), calendar: calendar) == 3)
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-12-05T23:00"), calendar: calendar) == 2)
        // Un dimanche, la fenêtre court jusqu'au dimanche d'après.
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-11-29T08:00"), calendar: calendar) == 8)
    }

    /// Acceptée pendant la semaine prévue, la décharge anticipée ne la remplace pas : elle la double, inchangé.
    @Test func anEarlyDeloadAcceptedDuringThePlannedWeekKeepsIt() throws {
        let during = profile(accepted: "2026-12-08T08:00")
        let today = try #require(BlockSchedule.today(block: block, profile: during, now: TestClock.date("2026-12-09T10:00"),
                                                     calendar: calendar))
        #expect(!today.plannedDeloadSkipped && today.isPlannedDeload)
    }

    @Test func theAnnouncementSaysNormalWeekOnlyForALongEnoughEarlyDeload() {
        let now = TestClock.date("2026-12-05T10:00")
        #expect(BlockSchedule.upcomingDeload(block: block, profile: profile(accepted: "2026-12-01T08:00"), now: now,
                                             calendar: calendar)?.plannedDeloadSkipped == true)
        #expect(BlockSchedule.upcomingDeload(block: block, profile: profile(accepted: "2026-12-04T08:00"), now: now,
                                             calendar: calendar)?.plannedDeloadSkipped == false)
        #expect(BlockSchedule.upcomingDeload(block: block, profile: profile(accepted: "2026-12-05T08:00"), now: now,
                                             calendar: calendar)?.plannedDeloadSkipped == false)
    }

    /// Acceptée le dimanche 6 décembre, la décharge anticipée court jusqu'au dimanche 13 : elle couvre la semaine prévue, qui
    /// n'est pas « rendue normale ». Le Planning annonce la décharge, et les charges suivent la décharge anticipée.
    @Test func aSundayEarlyDeloadThatCoversThePlannedWeekKeepsItADeload() throws {
        let sunday = profile(accepted: "2026-12-06T08:00")
        let upcoming = try #require(BlockSchedule.upcomingDeload(block: block, profile: sunday,
                                                                 now: TestClock.date("2026-12-06T10:00"), calendar: calendar))
        #expect(!upcoming.plannedDeloadSkipped)
        let now = TestClock.date("2026-12-09T10:00")
        #expect(BlockSchedule.today(block: block, profile: sunday, now: now, calendar: calendar)?.isPlannedDeload == true)
        #expect(Deload.status(profile: sunday, block: block, now: now, calendar: calendar)
            == .active(since: TestClock.date("2026-12-06T08:00"), until: TestClock.date("2026-12-14T00:00")))
        // Acceptée le dimanche d'avant, elle finit avant la semaine prévue et la remplace.
        let earlier = profile(accepted: "2026-11-29T08:00")
        #expect(BlockSchedule.upcomingDeload(block: block, profile: earlier, now: TestClock.date("2026-12-02T10:00"),
                                             calendar: calendar)?.plannedDeloadSkipped == true)
    }

    /// Les semaines du changement d'heure (Europe/Paris) : une journée de 25 h ou de 23 h compte pour un jour.
    @Test func earlyDeloadDaysIgnoreDaylightSavingChanges() {
        // Passage à l'heure d'hiver le dimanche 25 octobre 2026.
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-10-20T08:00"), calendar: calendar) == 6)
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-10-21T23:30"), calendar: calendar) == 5)
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2026-10-25T08:00"), calendar: calendar) == 8)
        // Passage à l'heure d'été le dimanche 28 mars 2027.
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2027-03-23T08:00"), calendar: calendar) == 6)
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2027-03-24T00:30"), calendar: calendar) == 5)
        #expect(BlockSchedule.earlyDeloadDays(acceptedAt: TestClock.date("2027-03-28T08:00"), calendar: calendar) == 8)
    }

    @Test func theUpcomingDeloadIsAnnouncedUntilTheBlockEnds() {
        let upcoming = BlockSchedule.upcomingDeload(block: block, profile: nil, now: TestClock.date("2026-10-28T10:00"),
                                                    calendar: calendar)
        #expect(upcoming?.week.number == 6 && upcoming?.week.start == TestClock.date("2026-12-07T00:00"))
        #expect(BlockSchedule.upcomingDeload(block: block, profile: profile(accepted: "2026-12-01T08:00"),
                                             now: TestClock.date("2026-12-02T10:00"), calendar: calendar)?.plannedDeloadSkipped == true)
        #expect(BlockSchedule.upcomingDeload(block: block, profile: nil, now: TestClock.date("2026-12-15T10:00"),
                                             calendar: calendar) == nil)
    }

    // MARK: - Lancement

    private func week(_ text: String, profile: UserProfile? = nil) -> BlockToday? {
        BlockSchedule.today(block: block, profile: profile, now: TestClock.date(text), calendar: calendar)
    }

    @Test func theIntensificationWeekRaisesTheTargetRPEBeforeTheScore() {
        let launch = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.optimal), originalChosen: false,
                                           profile: nil, block: week("2026-12-02T10:00"))
        #expect(launch.day?.exercises.map(\.targetRPE) == [8.5, 9])
        #expect(launch.day?.exercises.map(\.sets) == [4, 3])
        #expect(launch.applied.map(\.kind) == [.blockIntensification])
        #expect(launch.loadFactor == 1 && launch.policy.allowsIncrease)
        // Une fatigue modérée s'applique par-dessus : elle plafonne aussi le RPE relevé.
        let tired = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.moderateFatigue), originalChosen: false,
                                          profile: nil, block: week("2026-12-02T10:00"))
        #expect(tired.day?.exercises.allSatisfy { $0.targetRPE == SessionAdjuster.fatigueRPECap } == true)
        #expect(tired.applied.map(\.kind) == [.blockIntensification, .volume, .rpeCap, .rest])
        // « Séance d'origine » refuse le score, pas la semaine du bloc.
        let original = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.moderateFatigue), originalChosen: true,
                                             profile: nil, block: week("2026-12-02T10:00"))
        #expect(original.day?.exercises.map(\.targetRPE) == [8.5, 9] && original.applied.map(\.kind) == [.blockIntensification])
    }

    @Test func accumulationAddsNothing() {
        let launch = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.optimal), originalChosen: false,
                                           profile: nil, block: week("2026-11-18T10:00"))
        #expect(launch.day == day && launch.applied.isEmpty)
    }

    @Test func thePlannedDeloadIsTheSameDeloadWithItsOwnReason() throws {
        let now = TestClock.date("2026-12-09T10:00")
        let status = Deload.status(profile: nil, block: block, now: now, calendar: calendar)
        let launch = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.optimal), originalChosen: false,
                                           profile: nil, deload: status, block: week("2026-12-09T10:00"))
        #expect(launch.day == DeloadAdjuster.apply(day).day)
        #expect(launch.applied == [DeloadAdjuster.plannedAdjustment])
        #expect(launch.loadFactor == DeloadAdjuster.loadFactor && !launch.policy.allowsIncrease)
        #expect(launch.historyLimit == TestClock.date("2026-12-07T00:00"))
    }

    @Test func anEarlyDeloadDuringTheIntensificationWeekSkipsTheIntensification() {
        let now = TestClock.date("2026-12-03T10:00")
        let accepted = profile(accepted: "2026-12-02T08:00")
        let launch = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.optimal), originalChosen: false,
                                           profile: nil, deload: Deload.status(profile: accepted, block: block, now: now,
                                                                               calendar: calendar),
                                           block: week("2026-12-03T10:00", profile: accepted))
        #expect(launch.applied == [DeloadAdjuster.adjustment])
        #expect(launch.day?.exercises.map(\.targetRPE) == [8, 8.5])
    }

    // MARK: - Séance du jour

    @Test func todaysSessionCarriesTheBlockThroughARescore() {
        let session = TodaySession(plannedDay: .strength(day), recovery: Fix.recovery(.normal), block: week("2026-12-02T10:00"))
        #expect(session.baseDay?.exercises.map(\.targetRPE) == [8.5, 9])
        #expect(session.adjusted?.day.exercises.map(\.targetRPE) == [8.5, 9])
        #expect(session.intensification == BlockAdjuster.intensificationAdjustment)
        #expect(!session.isLightened && !session.isPlannedDeload)
        let rescored = session.rescored(Fix.recovery(.optimal))
        #expect(rescored.block == session.block && rescored.activeDay?.exercises.map(\.targetRPE) == [8.5, 9])

        let deload = TodaySession(plannedDay: .strength(day), recovery: nil, deload: true, block: week("2026-12-09T10:00"))
        #expect(deload.isPlannedDeload && deload.intensification == nil && deload.title == "Push, décharge")
        let early = TodaySession(plannedDay: .strength(day), recovery: nil, deload: true, block: week("2026-12-03T10:00"))
        #expect(early.isDeload && !early.isPlannedDeload && early.intensification == nil)
    }
}
