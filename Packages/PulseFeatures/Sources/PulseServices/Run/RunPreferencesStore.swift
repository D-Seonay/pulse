import Foundation
import Synchronization

/// The run settings, kept per device: for now, the voice announcements at each kilometer.
public protocol RunPreferencesStore: Sendable {
    /// True by default, as long as the user has not turned them off.
    var announcesKilometres: Bool { get }
    func setAnnouncesKilometres(_ on: Bool)
}

/// Settings kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
public final class UserDefaultsRunPreferencesStore: RunPreferencesStore {
    static let announcesKilometresKey = "pulse.run.announcesKilometres"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var announcesKilometres: Bool {
        defaults.object(forKey: Self.announcesKilometresKey) as? Bool ?? true
    }

    public func setAnnouncesKilometres(_ on: Bool) {
        defaults.set(on, forKey: Self.announcesKilometresKey)
    }
}

/// In-memory settings, for tests and previews.
public final class InMemoryRunPreferencesStore: RunPreferencesStore {
    private let announces: Mutex<Bool>

    public init(announcesKilometres: Bool = true) {
        announces = Mutex(announcesKilometres)
    }

    public var announcesKilometres: Bool {
        announces.withLock { $0 }
    }

    public func setAnnouncesKilometres(_ on: Bool) {
        announces.withLock { $0 = on }
    }
}
