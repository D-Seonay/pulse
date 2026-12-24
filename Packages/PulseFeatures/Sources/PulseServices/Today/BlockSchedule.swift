import Foundation
import PulseDomain

/// The active program's block seen on a day of one of its weeks (#247).
public struct BlockToday: Sendable, Equatable {
    public var week: BlockWeek
    /// True during the planned deload week made normal: an early deload (ACWR) of at least 5 days started in the 10 days before
    /// it, so we do not deload twice (`BlockSchedule.earlyDeloadDone`).
    public var plannedDeloadSkipped: Bool

    public init(week: BlockWeek, plannedDeloadSkipped: Bool = false) {
        self.week = week
        self.plannedDeloadSkipped = plannedDeloadSkipped
    }

    /// True during the planned deload week, which applies.
    public var isPlannedDeload: Bool { week.phase == .deload && !plannedDeloadSkipped }

    public var isIntensification: Bool { week.phase == .intensification }
}

/// The weeks of a block against the early deload (#247). The order of a session's instructions is fixed:
/// 1. current pains remove or replace exercises (`PainAdjuster`);
/// 2. a deload in progress, early (ACWR) or planned, removes 40% of the sets (`DeloadAdjuster`); otherwise the
///    intensification week raises the target RPE (`BlockAdjuster`); accumulation adds nothing;
/// 3. the day's score adjusts what remains (`SessionAdjuster`): moderate fatigue also caps a raised RPE.
public enum BlockSchedule {
    /// An early deload started less than 10 days before the planned deload week replaces it, if it lasted long enough.
    public static let earlyDeloadWindowDays = 10

    /// The calendar days an early deload must last, from the day of acceptance to the end of its window (`Deload.windowEnd`), to
    /// replace the planned deload week (#274). An early deload runs until Sunday: accepted Monday to Wednesday, it lasts 7 to 5
    /// days and counts as a deload week; accepted Thursday or later (4 days or fewer), it only lightens the end of the week and
    /// the planned week stays a deload **(builder's choice)**.
    public static let minimumEarlyDeloadDays = 5

    /// The block week of `now`; `nil` with no block, before its start, after its end or for an unreadable block.
    public static func today(block: TrainingBlock?, profile: UserProfile?, now: Date, calendar: Calendar) -> BlockToday? {
        guard case .running(let week)? = block?.position(on: now, calendar: calendar) else { return nil }
        let skipped = week.phase == .deload && earlyDeloadDone(before: week, profile: profile, calendar: calendar)
        return BlockToday(week: week, plannedDeloadSkipped: skipped)
    }

    /// True if the most recent accepted early deload started in the 10 days before `week`, lasts at least
    /// `minimumEarlyDeloadDays` days and ended before the Monday of `week`. Accepted during the planned week, it doubles it and
    /// does not replace it; accepted the Sunday before, it runs until the Sunday of the planned week and covers it: the week
    /// stays a deload, not a normal week (loads follow the early deload, `Deload.status`). Everything is read from the
    /// acceptance date: the announcement of the week made normal (`upcomingDeload`) is right from the acceptance.
    public static func earlyDeloadDone(before week: BlockWeek, profile: UserProfile?, calendar: Calendar) -> Bool {
        guard let accepted = profile?.deloadWeekStartedAt,
              let windowStart = calendar.date(byAdding: .day, value: -earlyDeloadWindowDays, to: week.start) else { return false }
        return accepted >= windowStart && accepted < week.start
            && Deload.windowEnd(from: accepted, calendar: calendar) <= week.start
            && earlyDeloadDays(acceptedAt: accepted, calendar: calendar) >= minimumEarlyDeloadDays
    }

    /// The calendar days of an early deload accepted at `accepted`, acceptance day included, until the end of its window: 6 on a
    /// Tuesday, 3 on a Friday, 8 on a Sunday (the window runs until the following Sunday).
    public static func earlyDeloadDays(acceptedAt accepted: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: accepted)
        return calendar.dateComponents([.day], from: start, to: Deload.windowEnd(from: accepted, calendar: calendar)).day ?? 0
    }

    /// The planned deload week to announce, upcoming or in progress, and whether it will be made normal; `nil` with no block in
    /// progress or upcoming.
    public static func upcomingDeload(block: TrainingBlock?, profile: UserProfile?, now: Date,
                                      calendar: Calendar) -> BlockToday? {
        guard let block, let position = block.position(on: now, calendar: calendar), let week = block.deloadWeek(calendar: calendar)
        else { return nil }
        if case .finished = position { return nil }
        return BlockToday(week: week, plannedDeloadSkipped: earlyDeloadDone(before: week, profile: profile, calendar: calendar))
    }
}

extension Deload {
    /// The day's deload with the active program's block: an accepted early deload wins while its window runs; otherwise the
    /// planned deload week applies by itself, with no offer (declining the offer changes nothing), unless an early deload of at
    /// least 5 days preceded it by less than 10 days; otherwise the current decline, or nothing.
    public static func status(profile: UserProfile?, block: TrainingBlock?, now: Date, calendar: Calendar) -> DeloadStatus {
        let anticipated = status(profile: profile, now: now, calendar: calendar)
        if case .active = anticipated { return anticipated }
        if let today = BlockSchedule.today(block: block, profile: profile, now: now, calendar: calendar), today.isPlannedDeload {
            return .planned(since: today.week.start, until: today.week.end)
        }
        return anticipated
    }
}
