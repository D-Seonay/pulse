import AppIntents

/// A mixed-day Live Activity button: end the current step, pause or resume.
public enum MixedActivityControl: String, Sendable {
    case advance
    case pause
    case resume
}

/// The path of the mixed-day Live Activity buttons to the app's mixed-session service. Intents run in the app process, which sets
/// `handler` at launch; without `handler`, a button does nothing.
public enum MixedIntentBridge {
    @MainActor public static var handler: (@Sendable (MixedActivityControl) async -> Void)?

    public static func handle(_ control: MixedActivityControl) async {
        guard let handler = await handler else { return }
        await handler(control)
    }
}

/// « Étape suivante »: ends the current step and starts the next one, without unlocking the phone.
public struct MixedAdvanceIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Passer à l'étape suivante"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await MixedIntentBridge.handle(.advance)
        return .result()
    }
}

/// « Pause »: pauses the mixed session.
public struct MixedPauseIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Mettre la séance en pause"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await MixedIntentBridge.handle(.pause)
        return .result()
    }
}

/// « Reprendre »: restarts the paused mixed session.
public struct MixedResumeIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Reprendre la séance"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await MixedIntentBridge.handle(.resume)
        return .result()
    }
}
