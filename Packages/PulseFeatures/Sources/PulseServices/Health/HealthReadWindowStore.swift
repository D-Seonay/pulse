import Foundation
import PulseDomain
import Synchronization

/// The window, in days, over which the last Apple Health read succeeded for each type. When `WorkoutHistory` reads a
/// wider window, the read anchor is no longer enough: a full reread is needed once.
public protocol HealthReadWindowStore: Sendable {
    func days(for kind: HealthSampleKind) -> Int?
    func save(days: Int, for kind: HealthSampleKind)
}

/// Windows kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
/// The keys live in the suite's domain, which the full deletion empties entirely.
public final class UserDefaultsHealthReadWindowStore: HealthReadWindowStore {
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    static func key(for kind: HealthSampleKind) -> String {
        "pulse.healthReadWindow.\(kind.rawValue)"
    }

    public func days(for kind: HealthSampleKind) -> Int? {
        defaults.object(forKey: Self.key(for: kind)) as? Int
    }

    public func save(days: Int, for kind: HealthSampleKind) {
        defaults.set(days, forKey: Self.key(for: kind))
    }
}

/// Windows in memory, for tests and previews.
public final class InMemoryHealthReadWindowStore: HealthReadWindowStore {
    private let stored = Mutex<[HealthSampleKind: Int]>([:])

    public init() {}

    public func days(for kind: HealthSampleKind) -> Int? {
        stored.withLock { $0[kind] }
    }

    public func save(days: Int, for kind: HealthSampleKind) {
        stored.withLock { $0[kind] = days }
    }
}
