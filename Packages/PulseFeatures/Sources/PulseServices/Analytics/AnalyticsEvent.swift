import Foundation

/// A property value of an event: only coarse values (a step, a bucket, a yes or no), never a measure or free text.
public enum AnalyticsValue: Sendable, Equatable, Encodable {
    case string(String)
    case int(Int)
    case bool(Bool)

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        }
    }
}

/// A screen view (`name == nil`, with a `path`) or a named product event. An event without `path` is attributed to the last
/// screen viewed. Every event the app sends is built by a factory of `AnalyticsEvent+Catalog.swift` and listed in
/// docs/analytics.md.
public struct AnalyticsEvent: Sendable, Equatable {
    /// A stable kebab-case name, such as "workout-completed"; `nil` for a screen view.
    public let name: String?
    /// The screen path, such as "/today"; `nil` for an event that happens on the current screen.
    public let path: String?
    /// The screen title, in English whatever the app language, so that reports stay comparable.
    public let title: String?
    public let data: [String: AnalyticsValue]

    public init(name: String?, path: String? = nil, title: String? = nil, data: [String: AnalyticsValue] = [:]) {
        self.name = name
        self.path = path
        self.title = title
        self.data = data
    }

    public var isScreenView: Bool {
        name == nil
    }
}

/// Counts are only ever sent as buckets, so that no exact figure leaves the iPhone.
public enum AnalyticsBucket {
    /// "0", "1-3", "4-6", "7-9" or "10+": exercises in a session.
    public static func exercises(_ count: Int) -> String {
        bucket(count, bounds: [1, 4, 7, 10])
    }

    /// "0", "1-9", "10-19", "20-29" or "30+": sets in a session.
    public static func sets(_ count: Int) -> String {
        bucket(count, bounds: [1, 10, 20, 30])
    }

    /// "0", "1", "2-9", "10-49" or "50+": sessions in an import.
    public static func sessions(_ count: Int) -> String {
        bucket(count, bounds: [1, 2, 10, 50])
    }

    /// `bounds` are the ascending lower bounds of each bucket after "0"; the last one is open.
    static func bucket(_ count: Int, bounds: [Int]) -> String {
        guard let first = bounds.first, count >= first else { return "0" }
        for (index, lower) in bounds.enumerated() {
            guard index + 1 < bounds.count else { break }
            let upper = bounds[index + 1] - 1
            if count <= upper { return lower == upper ? "\(lower)" : "\(lower)-\(upper)" }
        }
        return "\(bounds[bounds.count - 1])+"
    }
}
