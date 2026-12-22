import Foundation
import Synchronization

/// "Share anonymous usage statistics", per device, on by default (audience measurement: anonymous, first-party, no tracking
/// across apps). The live tracker reads it before every event: turning it off stops sending at once.
public protocol AnalyticsPreferencesStore: Sendable {
    var isEnabled: Bool { get }
    func setEnabled(_ on: Bool)
}

/// Kept in `UserDefaults`, in a suite of its own: erasing all data (which empties the app's suite) does not turn statistics
/// back on for someone who turned them off. Only the suite name is kept: `UserDefaults` is not `Sendable`.
public final class UserDefaultsAnalyticsPreferencesStore: AnalyticsPreferencesStore {
    static let enabledKey = "pulse.analytics.enabled"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var isEnabled: Bool {
        defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    public func setEnabled(_ on: Bool) {
        defaults.set(on, forKey: Self.enabledKey)
    }
}

/// In memory, for tests and previews.
public final class InMemoryAnalyticsPreferencesStore: AnalyticsPreferencesStore {
    private let enabled: Mutex<Bool>

    public init(isEnabled: Bool = true) {
        enabled = Mutex(isEnabled)
    }

    public var isEnabled: Bool {
        enabled.withLock { $0 }
    }

    public func setEnabled(_ on: Bool) {
        enabled.withLock { $0 = on }
    }
}
