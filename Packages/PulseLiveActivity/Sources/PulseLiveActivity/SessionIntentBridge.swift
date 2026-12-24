import Foundation

/// The path of the Live Activity buttons to the app's session service. Intents run in the app process,
/// which sets `handler` at launch; without `handler`, a button does nothing.
public enum SessionIntentBridge {
    @MainActor public static var handler: (@Sendable (RestControl) async -> Void)?
    /// « Valider »: receives the set the activity was showing.
    @MainActor public static var validateHandler: (@Sendable (UUID) async -> Void)?

    public static func handle(_ control: RestControl) async {
        guard let handler = await handler else { return }
        await handler(control)
    }

    public static func validate(set setID: UUID) async {
        guard let validateHandler = await validateHandler else { return }
        await validateHandler(setID)
    }
}
