import Foundation

/// Reports each widget or control the first time it is seen on this device ("widget-installed"). What was reported is kept in
/// the statistics suite; nothing is kept while statistics are off, so turning them back on reports what is installed then.
public final class WidgetInstallReporter: Sendable {
    /// A widget kind in a family ("systemSmall"; "control" for a Control Center control).
    public struct Installed: Sendable, Hashable {
        public var kind: String
        public var family: String

        public init(kind: String, family: String) {
            self.kind = kind
            self.family = family
        }

        var key: String { "\(kind)|\(family)" }
    }

    static let reportedKey = "pulse.analytics.reportedWidgets"

    private let analytics: any AnalyticsTracking
    private let preferences: any AnalyticsPreferencesStore
    private let suiteName: String?

    public init(analytics: any AnalyticsTracking, preferences: any AnalyticsPreferencesStore, suiteName: String?) {
        self.analytics = analytics
        self.preferences = preferences
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    /// Sends one event per kind and family not reported yet, in a stable order.
    public func report(_ installed: [Installed]) {
        guard preferences.isEnabled else { return }
        var reported = Set(defaults.stringArray(forKey: Self.reportedKey) ?? [])
        let new = Set(installed).filter { !reported.contains($0.key) }.sorted { $0.key < $1.key }
        guard !new.isEmpty else { return }
        for widget in new {
            analytics.track(.widgetInstalled(kind: widget.kind, family: widget.family))
            reported.insert(widget.key)
        }
        defaults.set(reported.sorted(), forKey: Self.reportedKey)
    }
}
