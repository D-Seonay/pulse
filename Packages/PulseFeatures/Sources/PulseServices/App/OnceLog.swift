import Foundation
import Synchronization

/// What Pulse does only once per device. The raw value makes the stored key.
public enum OnceEvent: String, Sendable, CaseIterable {
    /// The « notifications désactivées » notice when a session starts, when iOS refuses the end-of-rest notification.
    case notificationsDisabledNotice
    /// The Apple Health access request: at onboarding (« Autoriser »), in Settings or from the check-in banner.
    case healthAccessRequest
}

/// Remembers what has already happened once, from one launch to the next.
public protocol OnceLog: Sendable {
    func hasHappened(_ event: OnceEvent) -> Bool
    func record(_ event: OnceEvent)
}

/// Log kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
/// The keys live in the suite's domain, which the full deletion empties entirely.
public final class UserDefaultsOnceLog: OnceLog {
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    static func key(for event: OnceEvent) -> String {
        "pulse.once.\(event.rawValue)"
    }

    public func hasHappened(_ event: OnceEvent) -> Bool {
        defaults.bool(forKey: Self.key(for: event))
    }

    public func record(_ event: OnceEvent) {
        defaults.set(true, forKey: Self.key(for: event))
    }
}

/// In-memory log, for tests and previews.
public final class InMemoryOnceLog: OnceLog {
    private let events: Mutex<Set<OnceEvent>>

    public init(_ events: Set<OnceEvent> = []) {
        self.events = Mutex(events)
    }

    public func hasHappened(_ event: OnceEvent) -> Bool {
        events.withLock { $0.contains(event) }
    }

    public func record(_ event: OnceEvent) {
        events.withLock { _ = $0.insert(event) }
    }
}
