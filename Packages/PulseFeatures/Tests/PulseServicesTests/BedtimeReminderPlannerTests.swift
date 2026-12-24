import Foundation
import PulseDomain
import PulseServices
import Testing

/// Goal 8 h, wake-up 07:00 on weekdays and 09:00 on weekends, reminder 30 minutes before; noon on Friday, November 20, 2026.
struct BedtimeReminderPlannerTests {
    private let calendar = TestClock.calendar
    private let now = TestClock.date("2026-11-20T12:00")

    private func plan(goal: Int = 480, weekday: Int? = 420, weekend: Int? = 540, enabled: Bool = true) -> SleepPlan {
        let profile = UserProfile(sleepGoalMinutes: goal, weekdayWakeMinutes: weekday, weekendWakeMinutes: weekend,
                                  bedtimeReminderEnabled: enabled, bedtimeReminderLeadMinutes: 30)
        return SleepPlan(profile: profile, wokeUp: [], calendar: calendar)
    }

    /// `nights`: the minutes asleep per wake-up day (« 2026-11-20 »); `lastNight`: the night ending on the day of `now`.
    /// `debts`: the 7-night debt per wake-up day.
    private func reminders(_ plan: SleepPlan? = nil, lastNight: Int? = nil, nights: [String: Int] = [:], debts: [String: Int] = [:],
                           sessions: [String: String] = [:], now: Date? = nil) -> [BedtimeReminder] {
        let now = now ?? self.now
        var nights = nights
        if let lastNight { nights[Self.dayKey(now)] = lastNight }
        return BedtimeReminderPlanner.reminders(plan: plan ?? self.plan(), nightAsleepMinutes: { nights[Self.dayKey($0)] },
                                                sleepDebtMinutes: { debts[Self.dayKey($0)] },
                                                sessionName: { day in sessions[Self.dayKey(day)] }, now: now,
                                                calendar: calendar)
    }

    /// From one hour on, the evening reminder talks about the 7-night debt rather than last night (#117).
    @Test func aSleepDebtOfAnHourOrMoreIsMentioned() {
        let withSession = reminders(lastNight: 370, debts: ["2026-11-20": 220], sessions: ["2026-11-21": "Push"])
        #expect(withSession.first?.body == "3 h 40 de retard sur 7 nuits et séance Push demain : vise tes 8 h.")
        let alone = reminders(lastNight: 370, debts: ["2026-11-20": 220])
        #expect(alone.first?.body == "3 h 40 de retard sur 7 nuits : vise tes 8 h cette nuit.")
    }

    @Test func aSmallSleepDebtKeepsTheShortNightText() {
        let planned = reminders(lastNight: 370, debts: ["2026-11-20": 45])
        #expect(planned.first?.body.hasPrefix("Nuit courte hier") == true)
    }

    /// A debt that comes only from last night (1 h 50 under the goal, 1 h 50 of debt) is called « nuit courte ».
    @Test func aDebtMadeOfLastNightAloneKeepsTheShortNightText() {
        let planned = reminders(lastNight: 370, debts: ["2026-11-20": 110])
        #expect(planned.first?.body == "Nuit courte hier (6 h 10) : vise tes 8 h cette nuit.")
    }

    /// « 2026-11-23 » for the given day, in Paris time.
    private static func dayKey(_ date: Date) -> String {
        let parts = TestClock.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func evening(_ day: String) -> Date { TestClock.date("\(day)T00:00") }

    @Test func sevenEveningsArePlanned() {
        let planned = reminders()
        #expect(BedtimeReminderPlanner.horizonEvenings == 7)
        #expect(planned.map(\.evening) == (20...26).map { evening(String(format: "2026-11-%02d", $0)) })
        #expect(planned.map(\.fireDate) == ["2026-11-21T00:15", "2026-11-22T00:15", "2026-11-22T22:15", "2026-11-23T22:15",
                                            "2026-11-24T22:15", "2026-11-25T22:15", "2026-11-26T22:15"].map { TestClock.date($0) })
    }

    @Test func disabledReminderPlansNothing() {
        #expect(reminders(plan(enabled: false)).isEmpty)
    }

    @Test func noAdvisedBedtimePlansNothing() {
        #expect(reminders(plan(weekday: nil, weekend: nil)).isEmpty)
    }

    @Test func pastReminderIsSkipped() {
        let planned = reminders(now: TestClock.date("2026-11-22T22:30"))
        #expect(planned.first?.evening == evening("2026-11-23"))
        #expect(planned.first?.fireDate == TestClock.date("2026-11-23T22:15"))
        #expect(planned.count == 6)
    }

    @Test func eveningsOutsideTheWindowAreSkippedNotTheOthers() {
        // Weekend wake-up at 12:00 for 6 h: bedtime 05:45, reminder 05:15, outside the window; the week stays at 00:15.
        let planned = reminders(plan(goal: 360, weekday: 420, weekend: 720))
        #expect(planned.count == 5)
        #expect(!planned.map(\.evening).contains(evening("2026-11-20")))
        #expect(!planned.map(\.evening).contains(evening("2026-11-21")))
    }

    @Test func titleGivesTheBedtime() {
        let planned = reminders()
        #expect(planned.first { $0.evening == evening("2026-11-22") }?.title == "Au lit avant 22:45")
        #expect(planned.first { $0.evening == evening("2026-11-20") }?.title == "Au lit avant 00:45")
    }

    @Test func bodyNamesTomorrowsSession() {
        let planned = reminders(sessions: ["2026-11-23": "Jambes"])
        #expect(planned.first { $0.evening == evening("2026-11-22") }?.body
            == "Séance Jambes demain : vise tes 8 h de sommeil.")
    }

    @Test func bodyMentionsAShortNightOnlyTonight() {
        let planned = reminders(lastNight: 370)
        #expect(planned.first?.evening == evening("2026-11-20"))
        #expect(planned.first?.body == "Nuit courte hier (6 h 10) : vise tes 8 h cette nuit.")
        #expect(planned.dropFirst().count == 6)
        #expect(planned.dropFirst().allSatisfy { !$0.body.contains("Nuit courte") })
    }

    @Test func bodyCombinesShortNightAndSession() {
        let planned = reminders(lastNight: 370, sessions: ["2026-11-21": "Jambes"])
        #expect(planned.first?.body == "Nuit courte hier (6 h 10) et séance Jambes demain : vise tes 8 h.")
    }

    @Test func bodyFallsBackToTheWakeTime() {
        let planned = reminders()
        #expect(planned.first { $0.evening == evening("2026-11-22") }?.body
            == "Pour tes 8 h de sommeil avant le réveil de 07:00.")
    }

    @Test func nightJustUnderTheGoalIsNotShort() {
        #expect(reminders(lastNight: 420).allSatisfy { !$0.body.contains("Nuit courte") })
    }

    @Test func eachEveningAppearsOnce() {
        let evenings = reminders().map(\.evening)
        #expect(Set(evenings).count == evenings.count)
        // The Friday reminder rings on Saturday at 00:15 and stays the Friday one.
        #expect(reminders().first?.evening == evening("2026-11-20"))
    }

    @Test func rescheduleAfterMidnightKeepsTheEveningStillPending() {
        let planned = reminders(now: TestClock.date("2026-11-21T00:05"))
        #expect(planned.count == 8)
        #expect(planned.first?.evening == evening("2026-11-20"))
        #expect(planned.first?.fireDate == TestClock.date("2026-11-21T00:15"))
        #expect(planned.dropFirst().first?.evening == evening("2026-11-21"))
        #expect(planned.dropFirst().first?.fireDate == TestClock.date("2026-11-22T00:15"))
        #expect(Set(planned.map(\.evening)).count == planned.count)
    }

    @Test func rescheduleAfterTheLateReminderDropsYesterday() {
        let planned = reminders(now: TestClock.date("2026-11-21T00:20"))
        #expect(planned.first?.evening == evening("2026-11-21"))
        #expect(planned.count == 7)
    }

    @Test func shortNightBelongsToTheEveningOfItsWakeDay() {
        let planned = reminders(nights: ["2026-11-20": 370], now: TestClock.date("2026-11-21T00:05"))
        #expect(planned.first { $0.evening == evening("2026-11-20") }?.body
            == "Nuit courte hier (6 h 10) : vise tes 8 h cette nuit.")
        let saturday = planned.first { $0.evening == evening("2026-11-21") }
        #expect(saturday != nil)
        #expect(saturday?.body.contains("Nuit courte") == false)
    }

    /// 20 recorded minutes do not make a « nuit courte (20 min) »: the night is incomplete, the reminder does not mention it (#197).
    @Test func anIncompleteNightIsNotCalledShort() {
        let planned = reminders(nights: ["2026-11-20": 20], now: TestClock.date("2026-11-20T12:00"))
        #expect(planned.first { $0.evening == evening("2026-11-20") }?.body.contains("Nuit courte") == false)
    }

    @Test func durationsAreWrittenLikeTheApp() {
        #expect(BedtimeReminderText.duration(minutes: 480) == "8 h")
        #expect(BedtimeReminderText.duration(minutes: 370) == "6 h 10")
        #expect(BedtimeReminderText.duration(minutes: 425) == "7 h 05")
        #expect(BedtimeReminderText.duration(minutes: 45) == "45 min")
    }
}
