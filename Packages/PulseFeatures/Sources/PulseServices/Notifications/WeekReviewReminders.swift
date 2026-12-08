import Foundation
import PulseDomain
import Synchronization

/// Le réglage du rappel du bilan de la semaine : allumé par défaut, le dimanche à 19 h.
public struct WeekReviewReminderSettings: Sendable, Equatable {
    /// 19 h, en minutes après minuit.
    public static let defaultMinutes = 19 * 60
    /// Les heures proposées : le dimanche de 16 h à 22 h, par demi-heure.
    public static let choices = Array(stride(from: 16 * 60, through: 22 * 60, by: 30))

    public var enabled: Bool
    /// L'heure du rappel, en minutes après minuit.
    public var minutes: Int

    public init(enabled: Bool = true, minutes: Int = WeekReviewReminderSettings.defaultMinutes) {
        self.enabled = enabled
        self.minutes = minutes
    }
}

/// Le réglage du rappel du bilan, gardé par appareil (hors du profil synchronisé, comme le rappel de check-in).
public protocol WeekReviewReminderStore: Sendable {
    var settings: WeekReviewReminderSettings { get }
    func save(_ settings: WeekReviewReminderSettings)
}

/// Réglage gardé dans `UserDefaults`, dans la suite que la suppression totale vide. Seul le nom de la suite est retenu :
/// `UserDefaults` n'est pas `Sendable`.
public final class UserDefaultsWeekReviewReminderStore: WeekReviewReminderStore {
    static let disabledKey = "pulse.weekReviewReminder.disabled"
    static let minutesKey = "pulse.weekReviewReminder.minutes"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var settings: WeekReviewReminderSettings {
        WeekReviewReminderSettings(enabled: !defaults.bool(forKey: Self.disabledKey),
                                   minutes: defaults.object(forKey: Self.minutesKey) as? Int
                                       ?? WeekReviewReminderSettings.defaultMinutes)
    }

    public func save(_ settings: WeekReviewReminderSettings) {
        defaults.set(!settings.enabled, forKey: Self.disabledKey)
        defaults.set(settings.minutes, forKey: Self.minutesKey)
    }
}

/// Réglage en mémoire, pour les tests et les aperçus.
public final class InMemoryWeekReviewReminderStore: WeekReviewReminderStore {
    private let stored: Mutex<WeekReviewReminderSettings>

    public init(settings: WeekReviewReminderSettings = WeekReviewReminderSettings()) {
        stored = Mutex(settings)
    }

    public var settings: WeekReviewReminderSettings { stored.withLock { $0 } }

    public func save(_ settings: WeekReviewReminderSettings) {
        stored.withLock { $0 = settings }
    }
}

/// Le rappel du bilan de la semaine : une notification locale répétée chaque dimanche à l'heure choisie, au texte générique ;
/// touchée, elle ouvre le bilan de la semaine qui se termine. Replanifiée quand le réglage change et à chaque retour au premier
/// plan (une autorisation donnée entre-temps dans les réglages d'iOS la fait apparaître). Les planifications passent l'une après
/// l'autre par une même file, et chacune relit le réglage : la dernière demande l'emporte.
public struct WeekReviewReminders: Sendable {
    /// Le dimanche, au sens de `Calendar.component(.weekday, …)`.
    public static let sunday = 1

    public static var title: String { String(localized: "Bilan de la semaine", bundle: .module) }
    public static var body: String { String(localized: "Ta semaine est prête : séances, sommeil, records", bundle: .module) }

    private let store: any WeekReviewReminderStore
    private let scheduler: any WeekReviewReminderScheduling
    private let notifications: (any NotificationAuthorizing)?
    private let queue: SerialTaskQueue

    /// `queue` : la file partagée par les copies ; l'app en passe une qui dure tout le lancement.
    public init(store: any WeekReviewReminderStore, scheduler: any WeekReviewReminderScheduling,
                notifications: (any NotificationAuthorizing)?, queue: SerialTaskQueue = SerialTaskQueue()) {
        self.store = store
        self.scheduler = scheduler
        self.notifications = notifications
        self.queue = queue
    }

    public var settings: WeekReviewReminderSettings { store.settings }

    /// Allume ou coupe le rappel. L'allumer demande l'autorisation des notifications (sans effet si elle a déjà été donnée ou
    /// refusée).
    public func setEnabled(_ enabled: Bool) async {
        var settings = store.settings
        settings.enabled = enabled
        store.save(settings)
        if enabled { _ = await notifications?.requestAuthorization() }
        await reschedule()
    }

    /// Choisit l'heure du rappel, en minutes après minuit.
    public func setMinutes(_ minutes: Int) async {
        var settings = store.settings
        settings.minutes = min(max(minutes, 0), 24 * 60 - 1)
        store.save(settings)
        await reschedule()
    }

    /// Remet le rappel au planificateur, d'après le réglage du moment.
    public func reschedule() async {
        try? await queue.run { [store, scheduler] in
            await scheduler.replaceWeekReviewReminder(with: Self.reminder(for: store.settings))
        }
    }

    /// Le rappel du réglage ; `nil` quand il est coupé.
    public static func reminder(for settings: WeekReviewReminderSettings) -> WeekReviewReminder? {
        guard settings.enabled else { return nil }
        return WeekReviewReminder(weekday: sunday, hour: settings.minutes / 60, minute: settings.minutes % 60, title: title,
                                  body: body)
    }
}
