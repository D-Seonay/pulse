/// Publishes the day's snapshot for the widget and the Lock Screen. Implemented by the app on top of the shared app group.
public protocol WidgetPublishing: Sendable {
    /// Replaces the published snapshot and asks the widget to reload.
    func publish(_ snapshot: WidgetSnapshot) async
    /// Shares the chosen theme (Ivory or Steel) with the widgets, and reloads them if it changed.
    func publishTheme(_ theme: Theme) async
    /// Shares the chosen appearance (Light, Dark or System) with the Home Screen widgets, and reloads them if it changed.
    func publishAppearance(_ appearance: Appearance) async
    /// Clears the shared snapshot, theme and appearance (full data deletion).
    func clear() async
}

/// A fake that keeps the published snapshots, themes and appearances, in order, and counts the clears.
public actor StubWidgetPublisher: WidgetPublishing {
    public private(set) var published: [WidgetSnapshot] = []
    public private(set) var publishedThemes: [Theme] = []
    public private(set) var publishedAppearances: [Appearance] = []
    public private(set) var clearCount = 0

    public init() {}

    public func publish(_ snapshot: WidgetSnapshot) async {
        published.append(snapshot)
    }

    public func publishTheme(_ theme: Theme) async {
        publishedThemes.append(theme)
    }

    public func publishAppearance(_ appearance: Appearance) async {
        publishedAppearances.append(appearance)
    }

    public func clear() async {
        clearCount += 1
    }
}
