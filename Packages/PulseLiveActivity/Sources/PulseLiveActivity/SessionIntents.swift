import AppIntents
import Foundation

/// « −30 s »: shortens the current rest, without making it end before now.
public struct RestMinus30Intent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Repos moins 30 secondes"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await SessionIntentBridge.handle(.minus30)
        return .result()
    }
}

/// « +30 s »: lengthens the current rest.
public struct RestPlus30Intent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Repos plus 30 secondes"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await SessionIntentBridge.handle(.plus30)
        return .result()
    }
}

/// « Passer »: stops the current rest.
public struct SkipRestIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Passer le repos"
    public static let isDiscoverable = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await SessionIntentBridge.handle(.skip)
        return .result()
    }
}

/// « Valider »: checks off the next displayed set, with its suggestion, and starts the rest as in the app. The set
/// identifier travels with the button: an activity lagging behind the session does not check off another set.
public struct ValidateSetIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Valider la série"
    public static let isDiscoverable = false

    @Parameter(title: "Série")
    public var setID: String

    public init() {}

    public init(setID: UUID) {
        self.setID = setID.uuidString
    }

    public func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: setID) {
            await SessionIntentBridge.validate(set: id)
        }
        return .result()
    }
}

/// The package's intents, which the app and `PulseWidgets` declare in their own `AppIntentsPackage`.
public struct PulseLiveActivityIntents: AppIntentsPackage {}
