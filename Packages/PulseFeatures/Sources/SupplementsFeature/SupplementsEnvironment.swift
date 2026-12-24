import Foundation
import PulseDomain
import PulseServices

/// Everything the supplements screens need from outside: the supplement service, notification authorization, weigh-ins and
/// the clock.
public struct SupplementsEnvironment: Sendable {
    public var service: SupplementService
    public var notifications: any NotificationAuthorizing
    /// The weigh-ins: a weight-based dose with no known weight offers to add one (#182); `nil`: no entry here.
    public var body: BodyService?
    public var calendar: Calendar
    public var now: @Sendable () -> Date

    public init(service: SupplementService, notifications: any NotificationAuthorizing, body: BodyService? = nil,
                calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.service = service
        self.notifications = notifications
        self.body = body
        self.calendar = calendar
        self.now = now
    }
}
