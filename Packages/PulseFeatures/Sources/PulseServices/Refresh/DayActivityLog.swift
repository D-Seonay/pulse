import Foundation
import Synchronization

/// What the app remembers of its activity to decide on the morning notification: the last opening, the last day announced,
/// and the time of the notification scheduled for later (score without sleep, #199).
public protocol DayActivityLog: Sendable {
    func lastOpenedAt() -> Date?
    func markOpened(at: Date)
    func lastNotifiedDay() -> Date?
    func markNotified(day: Date)
    /// The time the last morning notification scheduled for later rings; once past, it has rung.
    func pendingMorningScoreDate() -> Date?
    func markMorningScorePending(at: Date)
}

/// Log kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
/// Both keys live in the suite's domain, which the full deletion clears entirely.
public final class UserDefaultsDayActivityLog: DayActivityLog {
    static let lastOpenedAtKey = "pulse.lastOpenedAt"
    static let lastNotifiedDayKey = "pulse.lastNotifiedDay"
    static let pendingMorningScoreKey = "pulse.pendingMorningScoreAt"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func lastOpenedAt() -> Date? {
        defaults.object(forKey: Self.lastOpenedAtKey) as? Date
    }

    public func markOpened(at date: Date) {
        defaults.set(date, forKey: Self.lastOpenedAtKey)
    }

    public func lastNotifiedDay() -> Date? {
        defaults.object(forKey: Self.lastNotifiedDayKey) as? Date
    }

    public func markNotified(day: Date) {
        defaults.set(day, forKey: Self.lastNotifiedDayKey)
    }

    public func pendingMorningScoreDate() -> Date? {
        defaults.object(forKey: Self.pendingMorningScoreKey) as? Date
    }

    public func markMorningScorePending(at date: Date) {
        defaults.set(date, forKey: Self.pendingMorningScoreKey)
    }
}

/// Log in memory, for tests and previews.
public final class InMemoryDayActivityLog: DayActivityLog {
    private struct State {
        var lastOpenedAt: Date?
        var lastNotifiedDay: Date?
        var pendingMorningScoreAt: Date?
    }

    private let state = Mutex(State())

    public init() {}

    public func lastOpenedAt() -> Date? {
        state.withLock { $0.lastOpenedAt }
    }

    public func markOpened(at date: Date) {
        state.withLock { $0.lastOpenedAt = date }
    }

    public func lastNotifiedDay() -> Date? {
        state.withLock { $0.lastNotifiedDay }
    }

    public func markNotified(day: Date) {
        state.withLock { $0.lastNotifiedDay = day }
    }

    public func pendingMorningScoreDate() -> Date? {
        state.withLock { $0.pendingMorningScoreAt }
    }

    public func markMorningScorePending(at date: Date) {
        state.withLock { $0.pendingMorningScoreAt = date }
    }
}
