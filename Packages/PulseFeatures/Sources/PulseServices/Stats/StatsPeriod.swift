import Foundation

/// The common period of the Stats views: a sliding window that ends today inclusive (spec M7 §5).
public enum StatsPeriod: String, CaseIterable, Sendable, Identifiable {
    case week
    case month
    case quarter
    case year

    public var id: String { rawValue }

    public var days: Int {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .year: 365
        }
    }

    public var title: String {
        switch self {
        case .week: String(localized: "7 jours", bundle: .module)
        case .month: String(localized: "30 jours", bundle: .module)
        case .quarter: String(localized: "90 jours", bundle: .module)
        case .year: String(localized: "1 an", bundle: .module)
        }
    }

    /// From the start of the day `now − days + 1` to the start of tomorrow. The bounds are computed in calendar days: a clock change
    /// neither shifts nor shortens the window.
    public func interval(now: Date, calendar: Calendar) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return DateInterval(start: start, end: max(start, end))
    }

    /// The `days` days right before the period.
    public func previousInterval(now: Date, calendar: Calendar) -> DateInterval {
        let start = interval(now: now, calendar: calendar).start
        let previousStart = calendar.date(byAdding: .day, value: -days, to: start) ?? start
        return DateInterval(start: previousStart, end: start)
    }

    /// The curve bucket: one point per day, per week over a year to keep the curve readable.
    public var chartBucket: StatsBucket { self == .year ? .week : .day }

    /// The load bar bucket: per day over 7 days, per week beyond.
    public var loadBucket: StatsBucket { self == .week ? .day : .week }
}

/// A grouping of days: the day, or the week that starts on Monday (`WeekSchedule.weekStart`).
public enum StatsBucket: Sendable {
    case day
    case week
}

public struct StatsPoint: Sendable, Equatable, Identifiable {
    public var date: Date
    public var value: Double

    public var id: Date { date }

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

/// A value and the same one over the previous period, for the tiles « +4 % vs 30 j précédents ».
public struct StatsComparison: Sendable, Equatable {
    public var value: Double
    public var previous: Double?

    /// The relative change; `nil` without a previous period or when it is 0.
    public var change: Double? {
        guard let previous, previous != 0 else { return nil }
        return (value - previous) / previous
    }

    public init(value: Double, previous: Double?) {
        self.value = value
        self.previous = previous
    }
}
