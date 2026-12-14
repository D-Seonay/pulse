import Foundation

/// Le rappel du bilan de la semaine : une notification répétée chaque semaine, le même jour à la même heure locale, avec un
/// titre et un corps déjà écrits.
public struct WeekReviewReminder: Sendable, Equatable {
    /// Le jour de la semaine au sens de `Calendar` : 1 pour dimanche.
    public var weekday: Int
    public var hour: Int
    public var minute: Int
    public var title: String
    public var body: String

    public init(weekday: Int, hour: Int, minute: Int, title: String, body: String) {
        self.weekday = weekday
        self.hour = hour
        self.minute = minute
        self.title = title
        self.body = body
    }
}

/// Planifie le rappel du bilan de la semaine. Implémenté par l'app au-dessus de `UNUserNotificationCenter`.
public protocol WeekReviewReminderScheduling: Sendable {
    /// Remplace le rappel en attente par celui-ci ; `nil` le retire.
    func replaceWeekReviewReminder(with reminder: WeekReviewReminder?) async
}

/// Doublure qui garde le dernier rappel planifié et compte les remplacements.
public actor StubWeekReviewReminderScheduler: WeekReviewReminderScheduling {
    public private(set) var reminder: WeekReviewReminder?
    public private(set) var replaceCount = 0

    public init() {}

    public func replaceWeekReviewReminder(with reminder: WeekReviewReminder?) async {
        self.reminder = reminder
        replaceCount += 1
    }
}
