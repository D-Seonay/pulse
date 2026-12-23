import Foundation
import PulseDomain

/// The mapping choices kept at the previous Hevy imports, by export exercise name.
public protocol HevyMappingStore: Sendable {
    func load() -> [String: HevyMappingChoice]
    func save(_ choices: [String: HevyMappingChoice])
}

/// Choices kept in `UserDefaults`, as JSON. Only the suite name is kept: `UserDefaults` is not `Sendable`.
/// The key lives in the suite's domain, which the full erase empties entirely.
public final class UserDefaultsHevyMappingStore: HevyMappingStore {
    static let key = "pulse.hevyMappings"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    /// Unreadable choices count as an empty table: the import then proposes its matches again.
    public func load() -> [String: HevyMappingChoice] {
        guard let data = defaults.data(forKey: Self.key) else { return [:] }
        let choices = logger.attempt("Correspondances Hevy illisibles") {
            try JSONDecoder().decode([String: HevyMappingChoice].self, from: data)
        }
        return choices ?? [:]
    }

    public func save(_ choices: [String: HevyMappingChoice]) {
        guard let data = logger.attempt("Correspondances Hevy non encodées", { try JSONEncoder().encode(choices) }) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
