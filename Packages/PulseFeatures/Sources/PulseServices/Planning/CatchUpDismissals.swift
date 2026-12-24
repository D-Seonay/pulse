import Foundation
import Synchronization

/// Remembers the missed days whose proposed catch-up the user declined on the Today tab.
public protocol CatchUpDismissals: Sendable {
    func isDismissed(_ missedDate: Date) -> Bool
    func dismiss(_ missedDate: Date)
}

/// Refusal kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`.
/// One key is enough: the proposed missed day is yesterday's, it changes every day, and an older refusal no longer counts.
public final class UserDefaultsCatchUpDismissals: CatchUpDismissals {
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    static let key = "pulse.catchUp.dismissedMissedDay"

    public func isDismissed(_ missedDate: Date) -> Bool {
        defaults.object(forKey: Self.key) as? Double == missedDate.timeIntervalSince1970
    }

    public func dismiss(_ missedDate: Date) {
        defaults.set(missedDate.timeIntervalSince1970, forKey: Self.key)
    }
}

/// In-memory refusal, for tests and previews.
public final class InMemoryCatchUpDismissals: CatchUpDismissals {
    private let dismissed = Mutex<Date?>(nil)

    public init() {}

    public func isDismissed(_ missedDate: Date) -> Bool {
        dismissed.withLock { $0 == missedDate }
    }

    public func dismiss(_ missedDate: Date) {
        dismissed.withLock { $0 = missedDate }
    }
}
