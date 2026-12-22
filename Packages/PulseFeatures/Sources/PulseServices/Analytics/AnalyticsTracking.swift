import Foundation
import Synchronization

/// Anonymous usage statistics (docs/analytics.md): screen views and product events, never a user or device identifier, never a
/// health value, never free text. Calls are fire-and-forget: they return at once, never throw and never block the caller. The
/// live implementation drops every event while "Share anonymous usage statistics" is off.
public protocol AnalyticsTracking: Sendable {
    func track(_ event: AnalyticsEvent)
    /// The screen size in points ("393x852"), known once a window exists. Nothing by default.
    func setScreen(_ screen: String)
}

public extension AnalyticsTracking {
    func setScreen(_ screen: String) {}
}

/// Sends nothing: Debug builds, unit tests, UI tests, previews and the widget extension.
public struct NoAnalytics: AnalyticsTracking {
    public init() {}

    public func track(_ event: AnalyticsEvent) {}
}

/// Keeps every tracked event in memory, for tests.
public final class RecordingAnalytics: AnalyticsTracking {
    private let recorded = Mutex<[AnalyticsEvent]>([])

    public init() {}

    public func track(_ event: AnalyticsEvent) {
        recorded.withLock { $0.append(event) }
    }

    public var events: [AnalyticsEvent] {
        recorded.withLock { $0 }
    }

    /// The names of the recorded events, screen views left out.
    public var names: [String] {
        events.compactMap(\.name)
    }

    /// The paths of the recorded screen views.
    public var screens: [String] {
        events.filter(\.isScreenView).compactMap(\.path)
    }
}
