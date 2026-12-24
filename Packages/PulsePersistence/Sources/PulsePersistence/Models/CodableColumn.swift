import Foundation
import os
import PulseDomain

/// Stores an array or a `Codable` struct in a `Data?` column (JSON), without a SwiftData relationship.
enum CodableColumn {
    /// The types for which an unreadable column has already been logged: a damaged row is read again on every screen
    /// refresh, one entry per type and per launch is enough to find it in the logs.
    private static let reportedUnreadable = OSAllocatedUnfairLock(initialState: Set<String>())

    static func encode<T: Encodable>(_ value: T) -> Data? {
        logger.attempt("Colonne JSON non encodée") { try JSONEncoder().encode(value) }
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data?, default fallback: T) -> T {
        guard let data else { return fallback }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            let name = String(describing: type)
            if reportedUnreadable.withLock({ $0.insert(name).inserted }) {
                logger.failure("Colonne JSON illisible", error)
            }
            return fallback
        }
    }
}

extension CodableColumn {
    /// Reads a list back element by element: an unreadable element, for example an adjustment kind added by a newer version,
    /// is skipped instead of emptying the whole list. A column that is not a JSON list returns an empty list.
    static func decodeList<T: Decodable>(_ type: T.Type, from data: Data?) -> [T] {
        decode([Lenient<T>].self, from: data, default: []).compactMap(\.value)
    }
}

/// A list element read back without making the list fail: `nil` if it is unreadable.
private struct Lenient<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: any Decoder) throws {
        // swiftlint:disable:next silent_try - un élément illisible est sauté (documenté), la liste reste lisible
        value = try? T(from: decoder)
    }
}

extension RawRepresentable where RawValue == String {
    /// Reads back an enumeration stored as text, with a fallback if the value is unknown.
    static func stored(_ raw: String, default fallback: Self) -> Self {
        Self(rawValue: raw) ?? fallback
    }
}
