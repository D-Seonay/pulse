import Foundation

/// The menstrual cycle phases Pulse can estimate. Only the luteal phase changes the score calculation: HRV drops and resting
/// heart rate rises there, without it being fatigue.
public enum CyclePhase: String, Sendable, Equatable, CaseIterable {
    case menstrual
    case follicular
    case ovulation
    case luteal
}

/// What the engine receives from the cycle for a day: the estimated phase, the luteal phases of previous cycles (one range of
/// days per cycle, oldest to newest), whose nights make the luteal baseline, and the first day of the current cycle. Pure:
/// nothing is read here.
public struct CycleContext: Sendable, Equatable {
    public var phase: CyclePhase
    /// The first and last day (at midnight) of the luteal phase of each complete cycle before the current cycle.
    public var previousLutealPhases: [ClosedRange<Date>]
    /// The first day (at midnight) of the last period. It does not move during the cycle: the luteal baseline is measured up to it
    /// (`RecoveryCalculator.lutealBaselinePhases`). `nil`: no bound (hand-written contexts).
    public var currentCycleStart: Date?

    public init(phase: CyclePhase, previousLutealPhases: [ClosedRange<Date>], currentCycleStart: Date? = nil) {
        self.phase = phase
        self.previousLutealPhases = previousLutealPhases
        self.currentCycleStart = currentCycleStart
    }
}

/// The cycle estimate at a date, drawn only from the period days logged in Apple Health.
public struct CycleEstimate: Sendable, Equatable {
    /// The first day of each retained period, at midnight, oldest to newest.
    public let periodStarts: [Date]
    /// The last logged day of the last period.
    public let lastPeriodEnd: Date
    /// The retained cycle length, in days: the mean of the latest complete cycles, 28 without two complete cycles.
    public let averageLength: Int
    /// The complete cycles of plausible length: those that count in the mean and in the luteal baseline.
    public let completeCycles: Int
    /// The day of the cycle, 1 being the first day of the last period.
    public let cycleDay: Int
    /// `nil` without recent data: last period too old, or beyond the expected length (next period probably not logged).
    public let phase: CyclePhase?
    /// The luteal phases of the complete cycles before the current cycle.
    public let previousLutealPhases: [ClosedRange<Date>]

    public var lastPeriodStart: Date? { periodStarts.last }

    /// What the engine receives; `nil` without a phase.
    public var context: CycleContext? {
        phase.map { CycleContext(phase: $0, previousLutealPhases: previousLutealPhases, currentCycleStart: lastPeriodStart) }
    }
}

/// Estimates the cycle phase of a day from the logged period days. A calendar estimate, not a measurement: Pulse is not a cycle
/// tracking tool, it only uses this to avoid mistaking the luteal phase for fatigue.
public enum CycleEstimator {
    /// The length used until there are two complete cycles.
    public static let defaultLength = 28
    /// The mean length is brought back into this range.
    public static let plausibleLengths = 21...40
    /// A cycle outside this range does not count: if longer, periods were probably not logged in between.
    static let countedLengths = 18...45
    /// The latest complete cycles whose length makes the mean.
    static let averagedCycles = 6
    /// The luteal phase lasts about 14 days: ovulation falls around the cycle length minus 14.
    public static let lutealLength = 14
    /// Ovulation covers its estimated day, plus or minus this number of days.
    public static let ovulationMargin = 1
    /// A last period older than this says nothing more about the phase of the day.
    public static let staleAfterDays = 60
    /// Beyond the expected length plus this margin, the phase is no longer estimated: the next periods were probably not logged.
    static let lateMarginDays = 7
    /// Two period days separated by at most this number of days belong to the same period.
    static let periodGapDays = 3
    /// A new period does not start less than this number of days after the previous one: earlier bleeding (spotting) does not open
    /// a cycle.
    static let minimumDaysBetweenPeriods = 15
    /// The period days to reread from Apple Health: enough for the mean of the last six cycles.
    public static let readWindowDays = 300

    /// The estimate at `day`; `nil` without any period day up to that day.
    public static func estimate(flowDays: [Date], on day: Date, calendar: Calendar) -> CycleEstimate? {
        let today = calendar.startOfDay(for: day)
        let days = Set(flowDays.map { calendar.startOfDay(for: $0) }).filter { $0 <= today }.sorted()
        let periods = periods(of: days, calendar: calendar)
        guard let last = periods.last, let sinceStart = Self.days(from: last.start, to: today, calendar: calendar) else {
            return nil
        }
        let cycles = zip(periods, periods.dropFirst()).compactMap { previous, next -> (start: Date, length: Int)? in
            guard let length = Self.days(from: previous.start, to: next.start, calendar: calendar),
                  countedLengths.contains(length) else { return nil }
            return (previous.start, length)
        }
        let length = averageLength(cycles.map(\.length))
        let cycleDay = sinceStart + 1
        let periodDays = (Self.days(from: last.start, to: last.end, calendar: calendar) ?? 0) + 1
        let phase = sinceStart > staleAfterDays ? nil : phase(cycleDay: cycleDay, periodDays: periodDays, length: length)
        let luteal = cycles.compactMap { lutealPhase(start: $0.start, length: $0.length, calendar: calendar) }
        return CycleEstimate(periodStarts: periods.map(\.start), lastPeriodEnd: last.end, averageLength: length,
                             completeCycles: cycles.count, cycleDay: cycleDay, phase: phase, previousLutealPhases: luteal)
    }

    /// The phase of a day of the cycle: the logged period, then the follicular phase, ovulation (length − 14, ± 1 day) and the
    /// luteal phase up to the expected length plus the margin.
    static func phase(cycleDay: Int, periodDays: Int, length: Int) -> CyclePhase? {
        let ovulationDay = length - lutealLength
        if cycleDay <= periodDays { return .menstrual }
        if cycleDay < ovulationDay - ovulationMargin { return .follicular }
        if cycleDay <= ovulationDay + ovulationMargin { return .ovulation }
        if cycleDay <= length + lateMarginDays { return .luteal }
        return nil
    }

    /// 28 days under two complete cycles; otherwise the mean of the last six, rounded and brought back between 21 and 40 days.
    static func averageLength(_ lengths: [Int]) -> Int {
        guard lengths.count >= 2 else { return defaultLength }
        let recent = lengths.suffix(averagedCycles)
        let mean = Int((Double(recent.reduce(0, +)) / Double(recent.count)).rounded())
        return min(max(mean, plausibleLengths.lowerBound), plausibleLengths.upperBound)
    }

    /// The luteal phase of a complete cycle: from the day after the end of ovulation to the day before the next period, based on
    /// the actual length of this cycle.
    static func lutealPhase(start: Date, length: Int, calendar: Calendar) -> ClosedRange<Date>? {
        let firstOffset = length - lutealLength + ovulationMargin
        guard firstOffset <= length - 1,
              let first = calendar.date(byAdding: .day, value: firstOffset, to: start),
              let last = calendar.date(byAdding: .day, value: length - 1, to: start) else { return nil }
        return first...last
    }

    /// The periods: close days grouped together, each with its first and last day. An isolated bleed too soon after the start of
    /// the previous period is ignored.
    static func periods(of days: [Date], calendar: Calendar) -> [(start: Date, end: Date)] {
        var periods: [(start: Date, end: Date)] = []
        for day in days {
            guard let current = periods.last,
                  let sinceEnd = Self.days(from: current.end, to: day, calendar: calendar),
                  let sinceStart = Self.days(from: current.start, to: day, calendar: calendar) else {
                periods.append((day, day))
                continue
            }
            if sinceEnd <= periodGapDays {
                periods[periods.count - 1].end = day
            } else if sinceStart >= minimumDaysBetweenPeriods {
                periods.append((day, day))
            }
        }
        return periods
    }

    private static func days(from start: Date, to end: Date, calendar: Calendar) -> Int? {
        calendar.dateComponents([.day], from: start, to: end).day
    }
}
