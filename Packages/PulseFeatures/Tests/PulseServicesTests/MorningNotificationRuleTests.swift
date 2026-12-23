import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

struct MorningNotificationRuleTests {
    private let calendar = TestClock.calendar
    private let morning = TestClock.date("2026-11-02T07:30")

    private func recovery(_ score: Double = 58, _ category: RecoveryCategory = .moderateFatigue,
                          day: String = "2026-11-02T00:00", estimated: Bool = false, missing: [Factor] = [],
                          asleep: Int? = nil) -> DailyRecovery {
        DailyRecovery(day: TestClock.date(day), score: score, category: category, isEstimated: estimated,
                      asleepMinutes: asleep, missingFactors: missing, calibration: .ready, createdAt: morning, updatedAt: morning)
    }

    private func session(_ recovery: DailyRecovery) throws -> TodaySession {
        let template = try #require(ContentLibrary.bundled.programTemplate(id: "ppl-3"))
        let program = ProgramAdopter(library: .bundled).adopt(template, equipment: .fullGym, painAreas: [], restWeekdays: [], now: morning)
        return TodaySession(plannedDay: TodayPlanner.plan(program: program, on: morning, calendar: calendar), recovery: recovery)
    }

    private func announcement(_ recovery: DailyRecovery, profile: UserProfile = UserProfile(), lastOpenedAt: Date? = nil,
                              lastNotifiedDay: Date? = nil, pendingAt: String? = nil,
                              now: String = "2026-11-02T07:30") throws -> MorningNotificationRule.Announcement? {
        MorningNotificationRule.announcement(recovery: recovery, session: try session(recovery), profile: profile,
                                             lastOpenedAt: lastOpenedAt, lastNotifiedDay: lastNotifiedDay,
                                             pendingAt: pendingAt.map(TestClock.date), now: TestClock.date(now), calendar: calendar)
    }

    private func message(_ recovery: DailyRecovery, profile: UserProfile = UserProfile(), lastOpenedAt: Date? = nil,
                         lastNotifiedDay: Date? = nil, now: String = "2026-11-02T07:30") throws -> MorningScoreMessage? {
        try announcement(recovery, profile: profile, lastOpenedAt: lastOpenedAt, lastNotifiedDay: lastNotifiedDay, now: now)?.message
    }

    @Test func duringATrainingBreakTheMessageSaysNothingOfASession() throws {
        let profile = UserProfile(trainingBreaks: [TrainingBreak(reason: .illness, firstDay: TestClock.date("2026-11-01T00:00"),
                                                                 lastDay: TestClock.date("2026-11-04T00:00"),
                                                                 createdAt: TestClock.date("2026-11-01T08:00"))])
        #expect(try message(recovery(), profile: profile)?.body == "58 · fatigue modérée")
    }

    @Test func measuredMorningScoreGivesTheMessage() throws {
        let result = try #require(try message(recovery()))
        #expect(result.title == "Ton score du matin est prêt")
        #expect(result.body == "58 · fatigue modérée, séance allégée")
    }

    @Test func normalSessionHasNoSuffix() throws {
        let result = try #require(try message(recovery(72, .normal)))
        #expect(result.body == "72 · forme normale")
    }

    @Test func estimatedScoreIsNotAnnounced() throws {
        #expect(try message(recovery(estimated: true)) == nil)
    }

    @Test func disabledPreferenceIsRespected() throws {
        #expect(try message(recovery(), profile: UserProfile(morningScoreNotification: false)) == nil)
    }

    @Test func deadlineDefaultsToTen() throws {
        #expect(try message(recovery(), now: "2026-11-02T09:59") != nil)
        #expect(try message(recovery(), now: "2026-11-02T10:00") == nil)
        #expect(MorningNotificationRule.defaultDeadlineMinutes == 600)
    }

    @Test func customDeadline() throws {
        let profile = UserProfile(morningScoreDeadlineMinutes: 450)
        #expect(try message(recovery(), profile: profile, now: "2026-11-02T07:29") != nil)
        #expect(try message(recovery(), profile: profile, now: "2026-11-02T07:30") == nil)
    }

    @Test func openingAfterFourSilencesIt() throws {
        #expect(try message(recovery(), lastOpenedAt: TestClock.date("2026-11-02T07:00")) == nil)
        #expect(try message(recovery(), lastOpenedAt: TestClock.date("2026-11-02T02:00")) != nil)
        #expect(try message(recovery(), lastOpenedAt: TestClock.date("2026-11-01T22:00")) != nil)
    }

    @Test func oncePerDay() throws {
        #expect(try message(recovery(), lastNotifiedDay: TestClock.date("2026-11-02T00:00")) == nil)
        #expect(try message(recovery(), lastNotifiedDay: TestClock.date("2026-11-01T00:00")) != nil)
    }

    // MARK: - Partial score (#199)

    /// With sleep, the announcement goes out right away.
    @Test func aCompleteScoreIsAnnouncedNow() throws {
        let result = try #require(try announcement(recovery()))
        #expect(result.fireDate == nil)
    }

    /// With no sleep at all, the score is partial: the notification is planned for one hour before the ceiling time (09:00 for
    /// a ceiling at 10:00), where it rings even without another Apple Health delivery. After that hour, it goes out right away.
    @Test func aScoreWithoutSleepIsPlannedForTheLastHour() throws {
        let partial = recovery(missing: [.sleep])
        #expect(try announcement(partial, now: "2026-11-02T04:10")?.fireDate == TestClock.date("2026-11-02T09:00"))
        #expect(try announcement(partial, now: "2026-11-02T08:59")?.fireDate == TestClock.date("2026-11-02T09:00"))
        let late = try #require(try announcement(partial, now: "2026-11-02T09:00"))
        #expect(late.fireDate == nil)
        #expect(try announcement(partial, now: "2026-11-02T10:00") == nil)
        #expect(MorningNotificationRule.partialScoreLeadMinutes == 60)
    }

    /// Once the planned time has passed, the notification has rung: nothing else goes out, neither a partial nor a complete score.
    @Test func afterThePlannedTimeNothingElseRings() throws {
        let partial = recovery(missing: [.sleep])
        #expect(try announcement(partial, pendingAt: "2026-11-02T09:00", now: "2026-11-02T09:05") == nil)
        #expect(try announcement(recovery(), pendingAt: "2026-11-02T09:00", now: "2026-11-02T09:05") == nil)
        // Before the planned time, the complete score replaces it right away; a score that is still partial plans it again.
        #expect(try announcement(recovery(), pendingAt: "2026-11-02T09:00", now: "2026-11-02T08:00")?.fireDate == .some(nil))
        #expect(try announcement(partial, pendingAt: "2026-11-02T09:00", now: "2026-11-02T08:00")?.fireDate
            == TestClock.date("2026-11-02T09:00"))
        // A time planned the day before holds nothing back today.
        #expect(try announcement(recovery(), pendingAt: "2026-11-01T09:00") != nil)
    }

    /// Incomplete night (#197): some sleep is recorded, but too little to count. More will not come: we announce right away.
    @Test func anIncompleteNightIsAnnouncedNow() throws {
        let incomplete = recovery(missing: [.sleep], asleep: 20)
        let result = try #require(try announcement(incomplete, now: "2026-11-02T06:45"))
        #expect(result.fireDate == nil)
    }

    /// The other missing factors hold nothing back: only sleep arrives late, at wake-up.
    @Test func otherMissingFactorsDoNotDelayTheMessage() throws {
        #expect(try announcement(recovery(missing: [.hrv]))?.fireDate == .some(nil))
        #expect(try announcement(recovery(missing: [.restingHeartRate]))?.fireDate == .some(nil))
    }

    @Test func thePlannedTimeFollowsACustomDeadline() throws {
        let profile = UserProfile(morningScoreDeadlineMinutes: 450)
        let partial = recovery(missing: [.sleep])
        #expect(try announcement(partial, profile: profile, now: "2026-11-02T06:29")?.fireDate == TestClock.date("2026-11-02T06:30"))
        #expect(try announcement(partial, profile: profile, now: "2026-11-02T06:30")?.fireDate == .some(nil))
        #expect(try announcement(partial, profile: profile, now: "2026-11-02T07:30") == nil)
    }

    @Test func yesterdaysScoreIsNotAnnounced() throws {
        #expect(try message(recovery(day: "2026-11-01T00:00")) == nil)
    }

    /// The bounds are local wall-clock times: 10:00 stays 10:00 on the day of the switch to winter or summer time.
    @Test func deadlineFollowsTheWallClockOnDSTDays() throws {
        let autumn = recovery(day: "2026-10-25T00:00")
        #expect(try message(autumn, now: "2026-10-25T09:30") != nil)
        #expect(try message(autumn, now: "2026-10-25T10:00") == nil)
        let spring = recovery(day: "2026-03-29T00:00")
        #expect(try message(spring, now: "2026-03-29T09:30") != nil)
        #expect(try message(spring, now: "2026-03-29T10:30") == nil)
    }

    @Test func fourOClockFollowsTheWallClockOnDSTDays() throws {
        let autumn = recovery(day: "2026-10-25T00:00")
        #expect(try message(autumn, lastOpenedAt: TestClock.date("2026-10-25T03:30"), now: "2026-10-25T07:30") != nil)
        #expect(try message(autumn, lastOpenedAt: TestClock.date("2026-10-25T04:30"), now: "2026-10-25T07:30") == nil)
        let spring = recovery(day: "2026-03-29T00:00")
        #expect(try message(spring, lastOpenedAt: TestClock.date("2026-03-29T04:30"), now: "2026-03-29T07:30") == nil)
    }
}
