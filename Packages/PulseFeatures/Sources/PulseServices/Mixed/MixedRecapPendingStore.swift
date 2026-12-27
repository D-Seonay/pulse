import Foundation
import Synchronization

/// The saved mixed session whose recap (RPE and note) is still owed: set when the session is saved, cleared when the recap is
/// completed. Kept per device, so a recap survives a process that dies after a finish from the Live Activity.
public protocol MixedRecapPendingStore: Sendable {
    func load() -> UUID?
    func save(_ id: UUID?)
}

/// The pending recap in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
public final class UserDefaultsMixedRecapPendingStore: MixedRecapPendingStore {
    static let key = "pulse.mixed.pendingRecap"

    private let suiteName: String?

    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func load() -> UUID? {
        defaults.string(forKey: Self.key).flatMap(UUID.init(uuidString:))
    }

    public func save(_ id: UUID?) {
        if let id {
            defaults.set(id.uuidString, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }
}

/// The pending recap in memory, for tests and previews.
public final class InMemoryMixedRecapPendingStore: MixedRecapPendingStore {
    private let id: Mutex<UUID?>

    public init(_ id: UUID? = nil) {
        self.id = Mutex(id)
    }

    public func load() -> UUID? {
        id.withLock { $0 }
    }

    public func save(_ id: UUID?) {
        self.id.withLock { $0 = id }
    }
}
