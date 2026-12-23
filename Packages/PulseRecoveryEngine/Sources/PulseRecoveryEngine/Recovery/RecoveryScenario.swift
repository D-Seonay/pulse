import Foundation
import PulseDomain

/// A replayable recovery scenario: history, the day's night and expected result.
/// Shared between the engine tests and the fake Apple Health provider (spec §12).
public struct RecoveryScenario: Codable, Sendable {
    public struct Expected: Codable, Sendable {
        /// `"measured"` or `"needsCheckIn"`.
        public var outcome: String
        public var category: RecoveryCategory?
        public var score: Double?
        /// `"ready"` or `"calibrating:N"`.
        public var calibration: String?
        public var missing: [Factor]
    }

    public var name: String
    public var day: Date
    public var history: [NightSample]
    public var today: NightSample
    public var expected: Expected

    /// Time zone in which the `"YYYY-MM-DD"` dates of the fixtures are interpreted, at midnight.
    public static let timeZone = TimeZone(identifier: "Europe/Paris") ?? .current

    /// Decoder accepting dates in the `"YYYY-MM-DD"` format, decoded at midnight Europe/Paris.
    public static var decoder: JSONDecoder {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = formatter.date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Date expected in the YYYY-MM-DD format: \(text)")
            }
            return date
        }
        return decoder
    }

    public enum LoadError: Error, Equatable {
        case notFound(String)
    }

    /// Loads `Fixtures/<name>.json` from the given bundle.
    public static func load(named name: String, from bundle: Bundle) throws -> RecoveryScenario {
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
            ?? bundle.url(forResource: name, withExtension: "json") else {
            throw LoadError.notFound(name)
        }
        return try decoder.decode(RecoveryScenario.self, from: Data(contentsOf: url))
    }
}
