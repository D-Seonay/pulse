import Foundation

/// Enveloppe versionnée des messages. Une version inconnue est signalée, jamais interprétée.
public enum WatchCodec {
    public static let version = 1
    /// Le dictionnaire WatchConnectivity : [key: Data].
    public static let key = "pulse"

    public enum Decoded: Equatable, Sendable {
        case message(WatchMessage)
        case unsupportedVersion(Int)
        case unreadable
    }

    private struct Header: Decodable {
        let version: Int
    }

    private struct Envelope: Codable {
        let version: Int
        let message: WatchMessage
    }

    // Dates telles que `Date` les garde (secondes depuis 2001, un Double écrit sans perte) : stratégie explicite, identique des
    // deux côtés. Une date revient à l'identique, sous la milliseconde comprise ; une commande vise le repos par son début exact.
    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .deferredToDate
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        return decoder
    }

    public static func encode(_ message: WatchMessage) throws -> Data {
        try makeEncoder().encode(Envelope(version: version, message: message))
    }

    public static func decode(_ data: Data?) -> Decoded {
        guard let data, let header = try? makeDecoder().decode(Header.self, from: data) else { return .unreadable }
        guard header.version == version else { return .unsupportedVersion(header.version) }
        guard let envelope = try? makeDecoder().decode(Envelope.self, from: data) else { return .unreadable }
        return .message(envelope.message)
    }
}
