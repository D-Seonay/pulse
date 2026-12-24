import Foundation
import PulseDomain

/// The JSON file of today's snapshot, in the app group container that the app and the extension share.
/// It holds only what `WidgetSnapshot` carries: never a raw health value.
public struct WidgetSnapshotFile: Sendable {
    public static let appGroupIdentifier = "group.fr.seonay.pulse"
    public static let fileName = "recovery-widget.json"

    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// `nil` when the device gives no access to the app group (tests, signing without the group).
    public static func appGroup(fileManager: FileManager = .default) -> WidgetSnapshotFile? {
        fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
            .map { WidgetSnapshotFile(url: $0.appendingPathComponent(fileName)) }
    }

    /// `nil` for a missing or unreadable file: the widget then shows « Score pas encore prêt ».
    public func read() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Returns `false` without rewriting when the file already holds this snapshot: the widget does not need to reload.
    @discardableResult
    public func write(_ snapshot: WidgetSnapshot) throws -> Bool {
        let data = try Self.encoder().encode(snapshot)
        if let existing = try? Data(contentsOf: url), existing == data { return false }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        return true
    }

    /// A file that is already missing is not an error.
    public func delete() throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }

    /// Sorted keys: the same snapshot always gives the same bytes.
    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
