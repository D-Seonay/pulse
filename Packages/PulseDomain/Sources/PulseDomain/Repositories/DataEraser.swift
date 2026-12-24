/// Options of the full deletion (spec M2 §7).
public struct EraseOptions: Sendable, Equatable {
    public var includeAppleHealth: Bool

    public init(includeAppleHealth: Bool) {
        self.includeAppleHealth = includeAppleHealth
    }
}

public protocol DataEraser: Sendable {
    func eraseEverything(options: EraseOptions) async throws
}

/// Cancels scheduled local notifications (implemented in M5).
public protocol NotificationCanceling: Sendable {
    func cancelAllScheduled() async
}
