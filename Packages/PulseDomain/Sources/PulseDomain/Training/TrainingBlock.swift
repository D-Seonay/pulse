import Foundation

/// The phase of a block week (#247): accumulation, then one intensification week, then one planned deload week.
public enum BlockPhase: String, Sendable, Codable, CaseIterable {
    case accumulation
    case intensification
    case deload
}

/// A program organized in a block (#247): 4 to 8 weeks starting on a Monday. Weeks 1 to N−2 accumulate, week N−1
/// intensifies, week N is a deload. After the last week the block is finished: it does not restart on its own.
public struct TrainingBlock: Sendable, Equatable, Codable {
    /// The possible durations, in weeks.
    public static let weekRange = 4...8

    /// The duration in weeks, clamped into `weekRange`.
    public var weeks: Int
    /// The Monday of the first week, as the civil day « 2026-12-14 »: the same in every time zone, like the dated week.
    public var startDayKey: String

    public init(weeks: Int, startDayKey: String) {
        self.weeks = Self.clamped(weeks)
        self.startDayKey = startDayKey
    }

    /// A block of `weeks` weeks that starts on the Monday of the week of `date`.
    public init(weeks: Int, startingWeekOf date: Date, calendar: Calendar) {
        self.init(weeks: weeks, startDayKey: CivilDay.key(for: Self.monday(of: date, calendar: calendar), calendar: calendar))
    }

    public static func clamped(_ weeks: Int) -> Int {
        min(max(weeks, weekRange.lowerBound), weekRange.upperBound)
    }

    /// The phase of week `number` (starting at 1) in a block of `weeks` weeks.
    public static func phase(ofWeek number: Int, weeks: Int) -> BlockPhase {
        if number >= weeks { return .deload }
        if number == weeks - 1 { return .intensification }
        return .accumulation
    }

    // MARK: - Dates

    /// Midnight of the first Monday; `nil` for an unreadable key.
    public func start(calendar: Calendar) -> Date? {
        CivilDay.date(for: startDayKey, calendar: calendar)
    }

    /// Midnight of the Monday after the last week (exclusive).
    public func end(calendar: Calendar) -> Date? {
        start(calendar: calendar).flatMap { calendar.date(byAdding: .day, value: 7 * weeks, to: $0) }
    }

    /// Week `number` (starting at 1); `nil` outside the block or for an unreadable key.
    public func week(_ number: Int, calendar: Calendar) -> BlockWeek? {
        guard (1...weeks).contains(number), let start = start(calendar: calendar),
              let weekStart = calendar.date(byAdding: .day, value: 7 * (number - 1), to: start),
              let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) else { return nil }
        return BlockWeek(number: number, total: weeks, phase: Self.phase(ofWeek: number, weeks: weeks), start: weekStart,
                         end: weekEnd)
    }

    /// The planned deload week, the last one.
    public func deloadWeek(calendar: Calendar) -> BlockWeek? {
        week(weeks, calendar: calendar)
    }

    /// Where the block stands on the day of `date`: upcoming, in progress (its week) or finished; `nil` for an unreadable key.
    public func position(on date: Date, calendar: Calendar) -> BlockPosition? {
        guard let start = start(calendar: calendar), let end = end(calendar: calendar) else { return nil }
        let day = calendar.startOfDay(for: date)
        if day < start { return .upcoming(start: start) }
        if day >= end { return .finished(end: end) }
        let days = calendar.dateComponents([.day], from: start, to: day).day ?? 0
        return week(days / 7 + 1, calendar: calendar).map(BlockPosition.running) ?? .finished(end: end)
    }

    /// The same block relaunched: same duration, starting on the Monday of `date` if it is a Monday, else the next Monday.
    public func relaunched(on date: Date, calendar: Calendar) -> TrainingBlock {
        TrainingBlock(weeks: weeks, startingWeekOf: Self.monday(onOrAfter: date, calendar: calendar), calendar: calendar)
    }

    // MARK: - Mondays

    /// Midnight of the Monday of the week of `date`.
    public static func monday(of date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        // `.weekday`: Sunday = 1, Monday = 2…; the gap to Monday goes from 0 (Monday) to 6 (Sunday).
        let offset = (calendar.component(.weekday, from: day) + 5) % 7
        return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
    }

    /// Midnight of the Monday after `date`, strictly: a Monday gives the next Monday.
    public static func nextMonday(after date: Date, calendar: Calendar) -> Date {
        let monday = monday(of: date, calendar: calendar)
        return calendar.date(byAdding: .day, value: 7, to: monday) ?? monday
    }

    /// Midnight of `date` if it is a Monday, else of the next Monday.
    public static func monday(onOrAfter date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        return monday(of: day, calendar: calendar) == day ? day : nextMonday(after: day, calendar: calendar)
    }
}

/// A week of a block: its rank (from 1) out of the total, its phase and bounds (Monday midnight, next Monday excluded).
public struct BlockWeek: Sendable, Equatable {
    public var number: Int
    public var total: Int
    public var phase: BlockPhase
    public var start: Date
    public var end: Date

    public init(number: Int, total: Int, phase: BlockPhase, start: Date, end: Date) {
        self.number = number
        self.total = total
        self.phase = phase
        self.start = start
        self.end = end
    }
}

/// Where a block stands on a given day.
public enum BlockPosition: Sendable, Equatable {
    /// The block starts on Monday `start`.
    case upcoming(start: Date)
    case running(BlockWeek)
    /// The last week has ended; `end` is the Monday after it.
    case finished(end: Date)
}
