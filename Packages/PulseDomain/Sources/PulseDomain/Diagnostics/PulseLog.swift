import Foundation
import os

/// Pulse's logs: one `Logger` per module, all under the app's subsystem (the bundle identifier). They help understand a bug
/// report when an Apple Health read, a SwiftData write or a notification fails silently. No health value goes in: the context
/// is fixed text, the error is private.
public enum PulseLog {
    /// The app's identifier, when the code runs outside a bundle (package tests).
    static let fallbackSubsystem = "fr.seonay.pulse"

    public static let subsystem = Bundle.main.bundleIdentifier ?? fallbackSubsystem

    /// A module's log (`persistence`, `health`, `notifications`…).
    public static func logger(_ category: String) -> Logger {
        Logger(subsystem: subsystem, category: category)
    }
}

extension Logger {
    /// Logs a caught error. `context` is a fixed text saying what failed; the error's domain and code are public (they are not
    /// values), its description stays private because it may quote data.
    public func failure(_ context: String, _ failure: any Error) {
        let error = failure as NSError
        self.error("""
            \(context, privacy: .public) [\(error.domain, privacy: .public) \(error.code, privacy: .public)] \
            \(String(describing: failure), privacy: .private)
            """)
    }

    /// A `try?` that logs: returns the value, or `nil` after noting the error. The fallback stays the caller's.
    public func attempt<T>(_ context: String, _ body: () throws -> T) -> T? {
        do {
            return try body()
        } catch {
            failure(context, error)
            return nil
        }
    }
}
