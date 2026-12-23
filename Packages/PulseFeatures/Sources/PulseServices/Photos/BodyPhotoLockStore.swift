import Foundation
import Synchronization

/// The « Verrouiller avec Face ID » setting for body photos, kept per device.
public protocol BodyPhotoLockStore: Sendable {
    /// True by default, until the user turns it off.
    var isLockEnabled: Bool { get }
    func setLockEnabled(_ on: Bool)
}

/// Setting kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
public final class UserDefaultsBodyPhotoLockStore: BodyPhotoLockStore {
    static let lockEnabledKey = "pulse.bodyPhotos.lockEnabled"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var isLockEnabled: Bool {
        defaults.object(forKey: Self.lockEnabledKey) as? Bool ?? true
    }

    public func setLockEnabled(_ on: Bool) {
        defaults.set(on, forKey: Self.lockEnabledKey)
    }
}

/// In-memory setting, for tests and previews.
public final class InMemoryBodyPhotoLockStore: BodyPhotoLockStore {
    private let enabled: Mutex<Bool>

    public init(isLockEnabled: Bool = true) {
        enabled = Mutex(isLockEnabled)
    }

    public var isLockEnabled: Bool {
        enabled.withLock { $0 }
    }

    public func setLockEnabled(_ on: Bool) {
        enabled.withLock { $0 = on }
    }
}
