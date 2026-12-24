import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Wednesday, November 18, 2026, 6:00: onboarding has been finished since November 1.
struct CheckInReminderRuleTests {
    private let calendar = TestClock.calendar
    private let now = TestClock.date("2026-11-18T06:00")
    private let onboarded = TestClock.date("2026-11-01T09:00")

    private func context(watch: String? = nil, onboarded: Date? = TestClock.date("2026-11-01T09:00"), doneToday: Bool = false,
                         weekdayWake: Int? = 7 * 60, weekendWake: Int? = 9 * 60) -> CheckInReminderContext {
        CheckInReminderContext(lastWatchSample: watch.map(TestClock.date), onboardingCompletedAt: onboarded, doneToday: doneToday,
                               weekdayWake: weekdayWake, weekendWake: weekendWake)
    }

    private func reminders(_ context: CheckInReminderContext,
                           settings: CheckInReminderSettings = CheckInReminderSettings()) -> [CheckInReminder] {
        CheckInReminderRule.reminders(settings: settings, context: context, now: now, calendar: calendar)
    }

    @Test func offeredAfterThreeDaysWithoutWatchData() {
        func offered(_ watch: String?, onboarded: Date? = onboarded) -> Bool {
            CheckInReminderRule.isOffered(lastWatchSample: watch.map(TestClock.date), onboardingCompletedAt: onboarded, now: now,
                                          calendar: calendar)
        }
        #expect(!offered("2026-11-17T06:30"), "A measurement yesterday: the watch is there")
        #expect(!offered("2026-11-16T06:30"))
        #expect(offered("2026-11-15T06:30"), "Three days without a measurement")
        #expect(offered(nil), "Never a measurement")
        #expect(!offered(nil, onboarded: TestClock.date("2026-11-16T20:00")), "A new profile waits for its first measurements")
        #expect(offered(nil, onboarded: TestClock.date("2026-11-15T20:00")))
        #expect(!offered(nil, onboarded: nil), "Not before the end of the onboarding")
    }

    @Test func oneReminderEachMorningAtTheUsualWakeTime() {
        let result = reminders(context())
        #expect(result.map(\.fireDate) == [TestClock.date("2026-11-18T07:00"), TestClock.date("2026-11-19T07:00")])
        #expect(result.first?.day == TestClock.date("2026-11-18T00:00"))
        #expect(result.allSatisfy { $0.title == "Comment tu te sens ?" })
        let friday = CheckInReminderRule.reminders(settings: CheckInReminderSettings(), context: context(),
                                                   now: TestClock.date("2026-11-20T06:00"), calendar: calendar)
        #expect(friday.last?.fireDate == TestClock.date("2026-11-21T09:00"), "On weekends, at the weekend wake-up time")
    }

    @Test func onlyTodayAndTomorrowAreBookedAhead() {
        // A watch put back one night with the iPhone locked cannot cancel anything: at most two reminders go off for nothing. A quick
        // answer or a background run reschedules and extends the rest.
        #expect(CheckInReminderRule.horizonDays == 2)
        let late = CheckInReminderRule.reminders(settings: CheckInReminderSettings(), context: context(),
                                                 now: TestClock.date("2026-11-18T07:30"), calendar: calendar)
        #expect(late.map(\.day) == [TestClock.date("2026-11-19T00:00")])
    }

    @Test func aChosenTimeWinsAndEightIsTheFallback() {
        let chosen = reminders(context(), settings: CheckInReminderSettings(chosenMinutes: 6 * 60 + 30))
        #expect(chosen.allSatisfy { calendar.dateComponents([.hour, .minute], from: $0.fireDate) == DateComponents(hour: 6, minute: 30) })
        let fallback = reminders(context(weekdayWake: nil, weekendWake: nil))
        #expect(fallback.allSatisfy { calendar.component(.hour, from: $0.fireDate) == 8 })
    }

    @Test func nothingTodayOnceTheCheckInOrAMeasuredScoreExists() {
        let result = reminders(context(doneToday: true))
        #expect(result.count == CheckInReminderRule.horizonDays - 1)
        #expect(result.first?.day == TestClock.date("2026-11-19T00:00"))
    }

    @Test func nothingTodayOnceTheTimeHasPassed() {
        let late = CheckInReminderRule.reminders(settings: CheckInReminderSettings(), context: context(),
                                                 now: TestClock.date("2026-11-18T07:00"), calendar: calendar)
        #expect(late.first?.day == TestClock.date("2026-11-19T00:00"))
    }

    @Test func nothingWhenTurnedOffOrWhenTheWatchSendsData() {
        #expect(reminders(context(), settings: CheckInReminderSettings(enabled: false)).isEmpty)
        #expect(reminders(context(watch: "2026-11-18T05:30")).isEmpty)
    }

    @Test func todayStillNeedsTheCheckInAfterTheReminderTime() {
        func needed(_ context: CheckInReminderContext, settings: CheckInReminderSettings = CheckInReminderSettings(),
                    at text: String = "2026-11-18T08:20") -> Bool {
            CheckInReminderRule.isNeededToday(settings: settings, context: context, now: TestClock.date(text), calendar: calendar)
        }
        #expect(needed(context()), "The 7:00 reminder has passed, the check-in is still to do")
        #expect(needed(context(), at: "2026-11-18T06:00"))
        #expect(!needed(context(doneToday: true)), "Today's check-in or measured score")
        #expect(!needed(context(), settings: CheckInReminderSettings(enabled: false)), "Setting turned off")
        #expect(!needed(context(watch: "2026-11-18T05:30")), "The watch is back")
        #expect(!needed(context(onboarded: nil)))
    }

    @Test func quickAnswersAreFullCheckIns() {
        #expect(CheckInQuickAnswer.allCases.map(\.title) == ["En forme", "Moyen", "Fatigué"])
        #expect(CheckInQuickAnswer.allCases.map { CheckInScorer.score($0.answers) } == [75, 50, 34])
    }
}
