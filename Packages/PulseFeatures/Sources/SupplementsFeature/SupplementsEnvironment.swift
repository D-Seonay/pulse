import Foundation
import PulseDomain
import PulseServices

/// Tout ce dont les écrans des compléments ont besoin du dehors : le service des compléments, l'autorisation des notifications,
/// les pesées et l'horloge.
public struct SupplementsEnvironment: Sendable {
    public var service: SupplementService
    public var notifications: any NotificationAuthorizing
    /// Les pesées : une dose selon le poids sans poids connu propose d'en ajouter une (#182) ; `nil` : pas de saisie ici.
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
