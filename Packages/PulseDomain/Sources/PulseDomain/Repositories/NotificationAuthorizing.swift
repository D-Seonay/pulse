import Foundation

/// Notification authorization request. Implemented by the app on top of `UNUserNotificationCenter`.
public protocol NotificationAuthorizing: Sendable {
    /// Returns true if the user allows notifications.
    func requestAuthorization() async -> Bool
}

/// Fake that answers `granted` and counts requests.
public actor StubNotificationAuthorizer: NotificationAuthorizing {
    private let granted: Bool
    public private(set) var requestCount = 0

    public init(granted: Bool) {
        self.granted = granted
    }

    public func requestAuthorization() async -> Bool {
        requestCount += 1
        return granted
    }
}

/// Authorization of Pulse notifications in iOS settings: not yet asked, denied or granted (provisional
/// included).
public enum NotificationAuthorizationStatus: Sendable, Equatable {
    case notDetermined
    case denied
    case authorized
}
