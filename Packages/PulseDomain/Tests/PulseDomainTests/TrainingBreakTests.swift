import Foundation
@testable import PulseDomain
import Testing

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}()

/// Midnight of `day` days after Monday 16 November 2026, in Paris.
private func day(_ offset: Int) -> Date {
    let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16)) ?? Date()
    return calendar.date(byAdding: .day, value: offset, to: monday) ?? monday
}

private func pause(_ first: Int, _ last: Int, reason: TrainingBreakReason = .vacation) -> TrainingBreak {
    TrainingBreak(reason: reason, firstDay: day(first), lastDay: day(last), createdAt: day(-10))
}

@Test func aBreakCoversItsDaysBothEndsIncluded() {
    let holidays = pause(2, 4)
    #expect(!holidays.contains(day(1).addingTimeInterval(23 * 3600), calendar: calendar))
    #expect(holidays.contains(day(2), calendar: calendar))
    #expect(holidays.contains(day(4).addingTimeInterval(23 * 3600), calendar: calendar))
    #expect(!holidays.contains(day(5), calendar: calendar))
    #expect(holidays.resumeDay(calendar: calendar) == day(5))
}

@Test func aBreakTouchesTheWeeksItOverlaps() {
    let holidays = pause(6, 8)
    #expect(holidays.overlapsWeek(startingOn: day(0), calendar: calendar))
    #expect(holidays.overlapsWeek(startingOn: day(7), calendar: calendar))
    #expect(!holidays.overlapsWeek(startingOn: day(14), calendar: calendar))
    #expect(![pause(9, 10)].touchWeek(startingOn: day(0), calendar: calendar))
}

@Test func theCurrentBreakIsTheRunningOrNextOne() {
    let breaks = [pause(-10, -5), pause(10, 12), pause(1, 3)]
    #expect(breaks.current(now: day(2), calendar: calendar) == breaks[2])
    #expect(breaks.current(now: day(5), calendar: calendar) == breaks[1])
    #expect(breaks.current(now: day(20), calendar: calendar) == nil)
}

@Test func aNewBreakTrimsTheOnesItOverlaps() {
    var profile = UserProfile()
    let long = pause(0, 13)
    profile.setTrainingBreak(long, calendar: calendar)
    profile.setTrainingBreak(pause(3, 5, reason: .illness), calendar: calendar)
    #expect(profile.trainingBreaks.map(\.reason) == [.vacation, .illness, .vacation])
    #expect(profile.trainingBreaks.map(\.firstDay) == [day(0), day(3), day(6)])
    #expect(profile.trainingBreaks.map(\.lastDay) == [day(2), day(5), day(13)])
    #expect(profile.trainingBreaks[0].id == long.id && profile.trainingBreaks[2].id != long.id)

    // Saving the same break again replaces it.
    var changed = profile.trainingBreaks[1]
    changed.lastDay = day(4)
    profile.setTrainingBreak(changed, calendar: calendar)
    #expect(profile.trainingBreaks.count == 3 && profile.trainingBreaks[1].lastDay == day(4))
}

@Test func endingABreakKeepsItsPastDaysOrRemovesIt() {
    var profile = UserProfile(trainingBreaks: [pause(0, 6), pause(10, 12)])
    profile.endTrainingBreak(profile.trainingBreaks[0].id, now: day(3).addingTimeInterval(9 * 3600), calendar: calendar)
    #expect(profile.trainingBreaks[0].lastDay == day(2))
    profile.endTrainingBreak(profile.trainingBreaks[1].id, now: day(3), calendar: calendar)
    #expect(profile.trainingBreaks.count == 1)
}
