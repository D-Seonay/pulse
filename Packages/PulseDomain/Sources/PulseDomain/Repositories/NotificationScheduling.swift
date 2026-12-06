import Foundation

/// Planifie la notification du score du matin. Implémenté par l'app au-dessus de `UNUserNotificationCenter`.
public protocol NotificationScheduling: Sendable {
    /// Remplace la notification du score du matin, envoyée ou en attente, par celle-ci : tout de suite quand `fireDate` est nul
    /// ou passé, sinon à cette heure-là. Un seul identifiant : une notification en attente remplacée ne sonne jamais.
    func scheduleMorningScore(_ message: MorningScoreMessage, at fireDate: Date?) async
    /// Retire la notification du score du matin, envoyée ou en attente.
    func cancelMorningScore() async
}

public extension NotificationScheduling {
    /// La notification du score du matin, envoyée tout de suite.
    func scheduleMorningScore(_ message: MorningScoreMessage) async {
        await scheduleMorningScore(message, at: nil)
    }
}

/// Doublure qui garde les messages planifiés et leur heure (`nil` : tout de suite), dans l'ordre, et compte les annulations.
public actor StubNotificationScheduler: NotificationScheduling {
    public private(set) var scheduled: [MorningScoreMessage] = []
    /// L'heure de chaque message de `scheduled`, au même rang ; `nil` pour un envoi immédiat.
    public private(set) var fireDates: [Date?] = []
    public private(set) var cancelCount = 0

    public init() {}

    public func scheduleMorningScore(_ message: MorningScoreMessage, at fireDate: Date?) async {
        scheduled.append(message)
        fireDates.append(fireDate)
    }

    public func cancelMorningScore() async {
        cancelCount += 1
    }
}
