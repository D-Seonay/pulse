import AppIntents

/// A Live Activity run button: Pause or Resume.
public enum RunControl: String, Sendable {
    case pause
    case resume
}

/// The path of the run Live Activity buttons to the app's run service. Intents run in the app
/// process, which sets `handler` at launch; without `handler`, a button does nothing.
public enum RunIntentBridge {
    @MainActor public static var handler: (@Sendable (RunControl) async -> Void)?

    public static func handle(_ control: RunControl) async {
        guard let handler = await handler else { return }
        await handler(control)
    }
}

/// « Pause »: pauses the current run.
public struct RunPauseIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Mettre la course en pause"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await RunIntentBridge.handle(.pause)
        return .result()
    }
}

/// « Reprendre »: restarts the paused run.
public struct RunResumeIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Reprendre la course"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await RunIntentBridge.handle(.resume)
        return .result()
    }
}
