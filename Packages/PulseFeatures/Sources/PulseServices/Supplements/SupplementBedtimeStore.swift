import Foundation
import Synchronization

/// The « au coucher » supplements that follow the nights (« Suivre mes nuits »), kept per device: the time they follow
/// comes from this iPhone's local Apple Health cache, and the setting stays with it.
public protocol SupplementBedtimeStore: Sendable {
    /// The supplements that follow the nights; none by default.
    var followingNights: Set<UUID> { get }
    func setFollowsNights(_ on: Bool, for supplementID: UUID)
}

/// Setting kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`. The key lives in the
/// suite's domain, which the full deletion empties entirely.
public final class UserDefaultsSupplementBedtimeStore: SupplementBedtimeStore {
    static let followingKey = "pulse.supplements.followingNights"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var followingNights: Set<UUID> {
        Set((defaults.stringArray(forKey: Self.followingKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    public func setFollowsNights(_ on: Bool, for supplementID: UUID) {
        var ids = followingNights
        if on { ids.insert(supplementID) } else { ids.remove(supplementID) }
        defaults.set(ids.map(\.uuidString).sorted(), forKey: Self.followingKey)
    }
}

/// In-memory setting, for tests and previews.
public final class InMemorySupplementBedtimeStore: SupplementBedtimeStore {
    private let ids: Mutex<Set<UUID>>

    public init(followingNights: Set<UUID> = []) {
        ids = Mutex(followingNights)
    }

    public var followingNights: Set<UUID> {
        ids.withLock { $0 }
    }

    public func setFollowsNights(_ on: Bool, for supplementID: UUID) {
        ids.withLock { stored in
            if on { stored.insert(supplementID) } else { stored.remove(supplementID) }
        }
    }
}
