import Foundation
import Synchronization

/// When to ask for an App Store rating (issue #96). Pure: the session count, the record and the versions are read before.
///
/// The request is only made at the recap of a strength session finished live: never during a session or a run, nor during
/// onboarding, since only this recap calls it. It comes from the 5th completed session, or earlier after a new record, and
/// at most once per app version.
public enum ReviewRequestRule {
    /// The number of completed sessions, the recap's one included, from which Pulse asks for a rating.
    public static let minimumCompletedSessions = 5

    /// True when the version is known, no request was made for it, and the session is at least the 5th completed or beat a
    /// record.
    public static func shouldAsk(completedSessions: Int, hasNewRecord: Bool, appVersion: String?,
                                 lastRequestedVersion: String?) -> Bool {
        guard let appVersion, !appVersion.isEmpty, appVersion != lastRequestedVersion else { return false }
        return completedSessions >= minimumCompletedSessions || hasNewRecord
    }
}

/// The last app version for which a rating was requested, kept per device.
public protocol ReviewRequestStore: Sendable {
    var lastRequestedVersion: String? { get }
    func setLastRequestedVersion(_ version: String)
}

/// Version kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
public final class UserDefaultsReviewRequestStore: ReviewRequestStore {
    static let lastRequestedVersionKey = "pulse.review.lastRequestedVersion"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var lastRequestedVersion: String? {
        defaults.string(forKey: Self.lastRequestedVersionKey)
    }

    public func setLastRequestedVersion(_ version: String) {
        defaults.set(version, forKey: Self.lastRequestedVersionKey)
    }
}

/// In-memory version, for tests and previews.
public final class InMemoryReviewRequestStore: ReviewRequestStore {
    private let version: Mutex<String?>

    public init(lastRequestedVersion: String? = nil) {
        version = Mutex(lastRequestedVersion)
    }

    public var lastRequestedVersion: String? {
        version.withLock { $0 }
    }

    public func setLastRequestedVersion(_ version: String) {
        self.version.withLock { $0 = version }
    }
}

/// The app's rating request: the rule, the current version (`CFBundleShortVersionString`) and its memory.
public struct ReviewPrompt: Sendable {
    /// Pulse's « Écrire un avis » page on the App Store, for the Settings link.
    public static let writeReviewURL = URL(string: "https://apps.apple.com/app/id6829265826?action=write-review")

    private let store: any ReviewRequestStore
    private let appVersion: String?

    public init(store: any ReviewRequestStore, appVersion: String?) {
        self.store = store
        self.appVersion = appVersion
    }

    /// True when the rule asks for a rating: the version is then remembered, so as not to ask again before the next one, even if
    /// iOS chooses to show nothing. Cheapest first: an already served version stops there, a record is enough, and sessions are
    /// only counted (`completedSessions`) as a last resort.
    public func claim(hasNewRecord: Bool, completedSessions: @Sendable () async -> Int) async -> Bool {
        let last = store.lastRequestedVersion
        guard let appVersion, !appVersion.isEmpty, appVersion != last else { return false }
        let count = hasNewRecord ? 0 : await completedSessions()
        guard ReviewRequestRule.shouldAsk(completedSessions: count, hasNewRecord: hasNewRecord, appVersion: appVersion,
                                          lastRequestedVersion: last) else { return false }
        store.setLastRequestedVersion(appVersion)
        return true
    }
}
