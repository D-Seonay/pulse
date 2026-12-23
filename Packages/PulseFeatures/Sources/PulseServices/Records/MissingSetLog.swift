import Foundation
import Synchronization

/// Since when each set a record depends on has been seen missing (#275): the records recompute waits for it only
/// `RecordsService.missingSetGrace`. The count starts from the device, not from the record's date: on a new iPhone, a
/// two-year-old record is awaited as much as any other.
public protocol MissingSetLog: Sendable {
    func firstSeen() -> [UUID: Date]
    func setFirstSeen(_ dates: [UUID: Date])
}

/// Dates kept in `UserDefaults`, in the suite that the full deletion clears. Only the suite name is kept:
/// `UserDefaults` is not `Sendable`.
public final class UserDefaultsMissingSetLog: MissingSetLog {
    static let key = "pulse.records.missingSetsFirstSeen"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func firstSeen() -> [UUID: Date] {
        let stored = defaults.dictionary(forKey: Self.key) as? [String: Date] ?? [:]
        return Dictionary(stored.compactMap { key, date in UUID(uuidString: key).map { ($0, date) } }) { first, _ in first }
    }

    public func setFirstSeen(_ dates: [UUID: Date]) {
        defaults.set(Dictionary(uniqueKeysWithValues: dates.map { ($0.key.uuidString, $0.value) }), forKey: Self.key)
    }
}

/// Dates in memory, for tests and previews.
public final class InMemoryMissingSetLog: MissingSetLog {
    private let dates = Mutex<[UUID: Date]>([:])

    public init() {}

    public func firstSeen() -> [UUID: Date] { dates.withLock { $0 } }

    public func setFirstSeen(_ dates: [UUID: Date]) { self.dates.withLock { $0 = dates } }
}
