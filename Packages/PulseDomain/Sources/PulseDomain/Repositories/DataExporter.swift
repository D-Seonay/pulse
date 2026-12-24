import Foundation

/// Full export of the user's data (spec M2 §6).
public protocol DataExporter: Sendable {
    func exportJSON() async throws -> URL
    func exportCSVArchive() async throws -> URL
}
