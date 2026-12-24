import Foundation

/// A session counted in the training load: load = minutes × RPE (spec §6.4).
public struct LoadSession: Sendable, Equatable, Codable {
    public var date: Date
    public var minutes: Double
    public var rpe: Double

    public var load: Double { minutes * rpe }

    public init(date: Date, minutes: Double, rpe: Double) {
        self.date = date
        self.minutes = minutes
        self.rpe = rpe
    }
}

/// Zone of the acute / chronic load ratio.
public enum ACWRZone: String, Sendable, Codable {
    case undertraining
    case optimal
    case elevated
    case risk

    public init(ratio: Double) {
        if ratio < 0.8 {
            self = .undertraining
        } else if ratio <= 1.3 {
            self = .optimal
        } else if ratio < 1.5 {
            self = .elevated
        } else {
            self = .risk
        }
    }
}

public struct ACWRResult: Sendable, Equatable {
    public let acute: Double
    public let chronic: Double
    public let ratio: Double
    public let zone: ACWRZone

    public init(acute: Double, chronic: Double, ratio: Double, zone: ACWRZone) {
        self.acute = acute
        self.chronic = chronic
        self.ratio = ratio
        self.zone = zone
    }
}

/// Acute load (7 days), chronic load (weekly average over 28 days) and their ratio.
public struct LoadCalculator: Sendable {
    /// Days of history required, current day included.
    public static let requiredHistoryDays = 28
    static let acuteWindow = 0...6
    static let chronicWindow = 0...27
    /// The two weeks before the acute week, in days before the day: the base the acute week is compared to.
    /// Two weeks, not three: after a two-week break, one full week just before the break does not make a base.
    static let baseWindow = 7...20
    /// The number of sessions carrying load needed in these two weeks. Below it, a high ratio means a return after a break,
    /// not an overload: it does not justify a deload.
    public static let minimumBaseSessions = 3

    private let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// `nil` without 28 days of history or without chronic load.
    public func acwr(sessions: [LoadSession], asOf day: Date, historyStart: Date) -> ACWRResult? {
        let dayStart = calendar.startOfDay(for: day)
        guard let historyDays = daysBetween(calendar.startOfDay(for: historyStart), dayStart),
              historyDays >= Self.requiredHistoryDays - 1 else { return nil }

        var acute = 0.0
        var chronicTotal = 0.0
        for session in sessions {
            guard let offset = daysBetween(calendar.startOfDay(for: session.date), dayStart) else { continue }
            if Self.acuteWindow.contains(offset) { acute += session.load }
            if Self.chronicWindow.contains(offset) { chronicTotal += session.load }
        }
        let chronic = chronicTotal / 4
        guard chronic > 0 else { return nil }
        let ratio = acute / chronic
        return ACWRResult(acute: acute, chronic: chronic, ratio: ratio, zone: ACWRZone(ratio: ratio))
    }

    /// True if the two weeks before the acute week (days −20 to −7 before `day`) count at least `minimumBaseSessions`
    /// sessions with a load. The ratio itself does not change: the rule only serves the deload suggestion.
    public func hasTrainingBase(sessions: [LoadSession], asOf day: Date) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        let base = sessions.filter { session in
            guard session.load > 0, let offset = daysBetween(calendar.startOfDay(for: session.date), dayStart) else { return false }
            return Self.baseWindow.contains(offset)
        }
        return base.count >= Self.minimumBaseSessions
    }

    private func daysBetween(_ from: Date, _ to: Date) -> Int? {
        calendar.dateComponents([.day], from: from, to: to).day
    }
}
