import Foundation
import Synchronization

/// The app version whose full records recompute succeeded.
public protocol RecordsRepairStore: Sendable {
    var repairedVersion: String? { get }
    func setRepairedVersion(_ version: String)
}

/// Version kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`. A full deletion
/// clears the suite: the recompute restarts once, on an empty history.
public final class UserDefaultsRecordsRepairStore: RecordsRepairStore {
    static let repairedVersionKey = "pulse.records.repairedVersion"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var repairedVersion: String? { defaults.string(forKey: Self.repairedVersionKey) }

    public func setRepairedVersion(_ version: String) {
        defaults.set(version, forKey: Self.repairedVersionKey)
    }
}

/// Version in memory, for tests and previews.
public final class InMemoryRecordsRepairStore: RecordsRepairStore {
    private let version: Mutex<String?>

    public init(_ version: String? = nil) {
        self.version = Mutex(version)
    }

    public var repairedVersion: String? { version.withLock { $0 } }

    public func setRepairedVersion(_ version: String) {
        self.version.withLock { $0 = version }
    }
}

/// The full records recompute that repairs what the end of a session no longer redoes (#214): it recomputes only the
/// session's exercises, where it used to recompute everything. The records of an exercise that is not redone thus stayed
/// as they were after an update that changes the calculation (loads to the hundredth of a kilo, #196), a failed recompute
/// or an iCloud import from another device. This recompute runs once per app version, and once after a change from
/// outside, in the foreground and off screen; the version is kept only if it succeeds.
public actor RecordsRepair {
    private let store: any RecordsRepairStore
    private let appVersion: String
    private let recompute: @Sendable () async throws -> Void
    /// A change from outside is waiting for its recompute.
    private var hasExternalChange = false
    private var isRunning = false

    public init(store: any RecordsRepairStore, appVersion: String, recompute: @escaping @Sendable () async throws -> Void) {
        self.store = store
        self.appVersion = appVersion
        self.recompute = recompute
    }

    /// An iCloud import brought sessions, sets, custom exercises or records: the next run recomputes.
    /// The root does not call it for an import that touches none of these nor for a time zone change (#275): each full
    /// recompute goes through the `RecordsService` queue, where the end of a session would wait behind it. A recompute done on
    /// a still partial history succeeds by leaving out the exercises that are waiting (`RecordsService`): the request is not
    /// kept, it would reread the whole history at each return to the app; the import that brings the missing sets does one.
    public func noteExternalChange() {
        hasExternalChange = true
    }

    /// Recomputes if this version has not done it yet or if an outside change is waiting. Returns true when a recompute
    /// succeeded. A run that arrives during a recompute does nothing; a failure leaves everything to redo at the next run.
    @discardableResult
    public func runIfNeeded() async -> Bool {
        guard !isRunning, hasExternalChange || store.repairedVersion != appVersion else { return false }
        isRunning = true
        defer { isRunning = false }
        // A change that arrived during the recompute will ask for its own.
        let hadExternalChange = hasExternalChange
        hasExternalChange = false
        do {
            try await recompute()
        } catch {
            hasExternalChange = hasExternalChange || hadExternalChange
            logger.failure("Full recomputation of the records not done", error)
            return false
        }
        store.setRepairedVersion(appVersion)
        return true
    }
}
