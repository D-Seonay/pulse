import Foundation
import PulseDomain
import PulseRecoveryEngine
import Synchronization

/// The « Tenir compte de mon cycle » setting (#243), kept per device, outside the synced profile: off by default.
public protocol CyclePreferenceStore: Sendable {
    var considersCycle: Bool { get }
    func setConsidersCycle(_ on: Bool)
}

/// Setting kept in `UserDefaults`, in the suite that the full deletion empties. Only the suite name is kept:
/// `UserDefaults` is not `Sendable`.
public final class UserDefaultsCyclePreferenceStore: CyclePreferenceStore {
    static let considersCycleKey = "pulse.cycle.considersCycle"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var considersCycle: Bool {
        defaults.bool(forKey: Self.considersCycleKey)
    }

    public func setConsidersCycle(_ on: Bool) {
        defaults.set(on, forKey: Self.considersCycleKey)
    }
}

/// Setting in memory, for tests and previews.
public final class InMemoryCyclePreferenceStore: CyclePreferenceStore {
    private let stored: Mutex<Bool>

    public init(considersCycle: Bool = false) {
        stored = Mutex(considersCycle)
    }

    public var considersCycle: Bool { stored.withLock { $0 } }

    public func setConsidersCycle(_ on: Bool) {
        stored.withLock { $0 = on }
    }
}

/// What Settings says about the periods read, setting on. Never the phase: Pulse is not a cycle tracking tool.
public enum CycleReading: Sendable, Equatable {
    /// No period day in the last 300 days: nothing noted in Apple Health, or read denied (HealthKit does not say
    /// which). The score is computed as usual.
    case noData
    /// Apple Health could not be read.
    case unreadable
    /// The latest periods noted start on that day; `estimatesPhase` is false when they are too old to place
    /// the day in the cycle.
    case lastPeriod(start: Date, estimatesPhase: Bool)
}

/// The outcome of a cycle read for the score.
public enum CycleRead: Sendable, Equatable {
    /// « Tenir compte de mon cycle » is off.
    case off
    /// The setting is on but Apple Health could not be read (iPhone locked in the background) and no earlier read is kept.
    case unreadable
    /// The setting is on and the flow days were read; `nil` without an estimated phase.
    case read(CycleContext?)

    /// What the engine receives.
    public var context: CycleContext? {
        if case .read(let context) = self { return context }
        return nil
    }
}

/// Reads the periods noted in Apple Health, on demand, and derives the day's phase from them (`CycleEstimator`) when the setting is
/// on. Nothing is written: no cache on disk, no profile field, nothing leaves the iPhone. The last successful read is
/// only kept in memory, for as long as the app lives: a background run, iPhone locked, cannot read Apple
/// Health and would otherwise keep the score without the cycle until the next return to the app.
public struct CycleTracking: Sendable {
    private let store: any CyclePreferenceStore
    private let source: any HealthCycleSource
    private let calendar: Calendar
    private let lastRead = LastFlowRead()

    /// The period days of the last successful read, in memory only.
    private final class LastFlowRead: Sendable {
        let days = Mutex<[Date]?>(nil)
    }

    public init(store: any CyclePreferenceStore, source: any HealthCycleSource, calendar: Calendar) {
        self.store = store
        self.source = source
        self.calendar = calendar
    }

    public var isEnabled: Bool { store.considersCycle }

    /// Turns the setting on: first asks to read menstrual flow (the iOS sheet, the first time). A request that
    /// fails (Apple Health unavailable) leaves the setting off and throws the error. A denied read is not visible: Settings
    /// will then say that no period is read.
    public func enable() async throws {
        try await source.requestMenstrualFlowAuthorization()
        store.setConsidersCycle(true)
    }

    public func disable() {
        store.setConsidersCycle(false)
        lastRead.days.withLock { $0 = nil }
    }

    /// What the engine receives for the day of `now`; `nil` with the setting off, Apple Health unreadable, or no estimated phase.
    public func context(at now: Date) async -> CycleContext? {
        await read(at: now).context
    }

    /// The day's cycle read, telling a setting that is off apart from a Health store that could not be read (#291): with the
    /// setting on and nothing read, the noon pass must not freeze a score computed without the cycle.
    public func read(at now: Date) async -> CycleRead {
        guard isEnabled else { return .off }
        switch await estimate(at: now) {
        case .failure: return .unreadable
        case .success(let estimate): return .read(estimate?.context)
        }
    }

    /// What Settings displays; `nil` with the setting off.
    public func reading(at now: Date) async -> CycleReading? {
        guard isEnabled else { return nil }
        switch await estimate(at: now) {
        case .failure: return .unreadable
        case .success(nil): return .noData
        case .success(let estimate?):
            guard let start = estimate.lastPeriodStart else { return .noData }
            return .lastPeriod(start: start, estimatesPhase: estimate.phase != nil)
        }
    }

    private struct ReadFailure: Error {}

    private func estimate(at now: Date) async -> Result<CycleEstimate?, ReadFailure> {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -CycleEstimator.readWindowDays, to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today) else { return .success(nil) }
        let days: [Date]
        do {
            days = try await source.menstrualFlowDays(from: start, to: end)
            lastRead.days.withLock { $0 = days }
        } catch {
            guard let remembered = lastRead.days.withLock({ $0 }) else { return .failure(ReadFailure()) }
            days = remembered
        }
        return .success(CycleEstimator.estimate(flowDays: days, on: now, calendar: calendar))
    }
}
