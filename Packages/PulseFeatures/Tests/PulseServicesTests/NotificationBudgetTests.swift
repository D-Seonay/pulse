import Foundation
import PulseDomain
import PulseServices
import Testing

/// iOS keeps at most 64 pending notifications and ignores the following ones without an error (#280): each notification
/// type has a budget, and the sum of the worst cases stays under Pulse's ceiling, with a margin.
struct NotificationBudgetTests {
    private let calendar = TestClock.calendar

    @Test func theBudgetsLeaveAMarginUnderTheSystemLimit() {
        #expect(NotificationBudget.ceiling < NotificationBudget.systemLimit)
        #expect(NotificationBudget.total <= NotificationBudget.ceiling)
        #expect(NotificationBudget.Kind.allCases.allSatisfy { NotificationBudget.budget(for: $0) > 0 })
        // A new type taken from the supplements must not leave them fewer than two reminders per day over their horizon.
        #expect(NotificationBudget.budget(for: .supplements) >= 2 * SupplementReminderPlanner.horizonDays)
    }

    /// Supplements come last: their budget is what remains under the ceiling once the other types are served.
    @Test func supplementsTakeWhatTheOtherKindsLeave() {
        let others = NotificationBudget.Kind.allCases.filter { $0 != .supplements }.map { NotificationBudget.budget(for: $0) }
        #expect(NotificationBudget.budget(for: .supplements) == NotificationBudget.ceiling - others.reduce(0, +))
        #expect(NotificationBudget.Kind.allCases.last == .supplements)
    }

    /// The real worst case, planners included: many supplements, bedtime reminder planned just after midnight (the previous
    /// day's reminder is still waiting), no-watch check-in, body photos, plus the notifications with a unique identifier.
    @Test func theWorstCaseFitsUnderTheCeiling() {
        let afterMidnight = TestClock.date("2026-11-21T00:05")
        let supplements = (0..<10).map { SupplementFixtures.supplement("S\($0)", minutes: 10 * 60 + $0, order: $0) }
        let supplementCount = SupplementReminderPlanner.reminders(schedule: SupplementFixtures.schedule(supplements),
                                                                  now: afterMidnight, enabled: true).count
        let bedtimeCount = bedtimeReminders(now: afterMidnight).count
        let checkInCount = CheckInReminderRule.reminders(
            settings: CheckInReminderSettings(),
            context: CheckInReminderContext(lastWatchSample: nil, onboardingCompletedAt: TestClock.date("2026-11-01T09:00"),
                                            doneToday: false, weekdayWake: 7 * 60, weekendWake: 9 * 60),
            now: afterMidnight, calendar: calendar).count
        let photoCount = BodyPhotoReminderPlanner.dates(interval: .everyTwoWeeks, lastPhoto: nil, now: afterMidnight,
                                                        calendar: calendar).count
        let singles: [NotificationBudget.Kind] = [.storageRefusal, .restEnd, .morningScore, .runForgotten, .weekReview]
        let singleCount = singles.map { NotificationBudget.budget(for: $0) }.reduce(0, +)

        #expect(bedtimeCount == NotificationBudget.budget(for: .bedtime), "The evening before and seven evenings to come")
        #expect(supplementCount == NotificationBudget.budget(for: .supplements))
        #expect(checkInCount <= NotificationBudget.budget(for: .checkIn))
        #expect(photoCount <= NotificationBudget.budget(for: .bodyPhoto))
        let worstCase = supplementCount + bedtimeCount + checkInCount + photoCount + singleCount
        #expect(worstCase <= NotificationBudget.ceiling)
    }

    /// Over the budget, the soonest are kept: today's reminders come before those of the following days.
    @Test func overTheBudgetTheSoonestAreKept() {
        let base = TestClock.date("2026-11-20T09:00")
        let dates = (0..<20).map { base.addingTimeInterval(TimeInterval(3_600 * (19 - $0))) }
        let kept = NotificationBudget.soonest(dates, for: .bodyPhoto) { $0 }
        #expect(kept.count == NotificationBudget.budget(for: .bodyPhoto))
        #expect(kept == Array(dates.sorted().prefix(NotificationBudget.budget(for: .bodyPhoto))))
    }

    private func bedtimeReminders(now: Date) -> [BedtimeReminder] {
        let profile = UserProfile(sleepGoalMinutes: 480, weekdayWakeMinutes: 420, weekendWakeMinutes: 540,
                                  bedtimeReminderEnabled: true, bedtimeReminderLeadMinutes: 30)
        let plan = SleepPlan(profile: profile, wokeUp: [], calendar: calendar)
        return BedtimeReminderPlanner.reminders(plan: plan, nightAsleepMinutes: { _ in nil }, sessionName: { _ in nil }, now: now,
                                                calendar: calendar)
    }
}
