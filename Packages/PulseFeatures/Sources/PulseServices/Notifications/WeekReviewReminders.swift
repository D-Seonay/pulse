import Foundation
import PulseDomain
import Synchronization

/// The week recap reminder setting: on by default, on Sunday at 19:00.
public struct WeekReviewReminderSettings: Sendable, Equatable {
    /// 19:00, in minutes after midnight.
    public static let defaultMinutes = 19 * 60
    /// The times offered: on Sunday from 16:00 to 22:00, every half hour.
    public static let choices = Array(stride(from: 16 * 60, through: 22 * 60, by: 30))

    public var enabled: Bool
    /// The reminder time, in minutes after midnight.
    public var minutes: Int

    public init(enabled: Bool = true, minutes: Int = WeekReviewReminderSettings.defaultMinutes) {
        self.enabled = enabled
        self.minutes = minutes
    }
}

/// The recap reminder setting, kept per device (outside the synced profile, like the check-in reminder).
public protocol WeekReviewReminderStore: Sendable {
    var settings: WeekReviewReminderSettings { get }
    func save(_ settings: WeekReviewReminderSettings)
}

/// Setting kept in `UserDefaults`, in the suite that the full deletion empties. Only the suite name is kept:
/// `UserDefaults` is not `Sendable`.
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

/// In-memory setting, for tests and previews.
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

/// The week recap reminder: a local notification repeated every Sunday at the chosen time, with generic text; once
/// tapped, it opens the recap of the week that is ending. Rescheduled when the setting changes and at each return to the
/// foreground (a permission granted meanwhile in the iOS settings makes it appear). Schedules run one after the other
/// through a single queue, and each rereads the setting: the last request wins.
public struct WeekReviewReminders: Sendable {
    /// Sunday, in the sense of `Calendar.component(.weekday, …)`.
    public static let sunday = 1

    public static var title: String { String(localized: "Bilan de la semaine", bundle: .module) }
    public static var body: String { String(localized: "Ta semaine est prête : séances, sommeil, records", bundle: .module) }

    private let store: any WeekReviewReminderStore
    private let scheduler: any WeekReviewReminderScheduling
    private let notifications: (any NotificationAuthorizing)?
    private let queue: SerialTaskQueue

    /// `queue`: the queue shared by the copies; the app passes one that lasts the whole launch.
    public init(store: any WeekReviewReminderStore, scheduler: any WeekReviewReminderScheduling,
                notifications: (any NotificationAuthorizing)?, queue: SerialTaskQueue = SerialTaskQueue()) {
        self.store = store
        self.scheduler = scheduler
        self.notifications = notifications
        self.queue = queue
    }

    public var settings: WeekReviewReminderSettings { store.settings }

    /// Turns the reminder on or off. Turning it on asks for notification permission (no effect if already granted or
    /// denied).
    public func setEnabled(_ enabled: Bool) async {
        var settings = store.settings
        settings.enabled = enabled
        store.save(settings)
        if enabled { _ = await notifications?.requestAuthorization() }
        await reschedule()
    }

    /// Chooses the reminder time, in minutes after midnight.
    public func setMinutes(_ minutes: Int) async {
        var settings = store.settings
        settings.minutes = min(max(minutes, 0), 24 * 60 - 1)
        store.save(settings)
        await reschedule()
    }

    /// Hands the reminder back to the scheduler, from the setting of the moment.
    public func reschedule() async {
        try? await queue.run { [store, scheduler] in
            await scheduler.replaceWeekReviewReminder(with: Self.reminder(for: store.settings))
        }
    }

    /// The reminder for the setting; `nil` when it is off.
    public static func reminder(for settings: WeekReviewReminderSettings) -> WeekReviewReminder? {
        guard settings.enabled else { return nil }
        return WeekReviewReminder(weekday: sunday, hour: settings.minutes / 60, minute: settings.minutes % 60, title: title,
                                  body: body)
    }
}
