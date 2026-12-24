import Foundation
import PulseDomain
import Synchronization

/// The pace of the body photo reminder, set in the Body photos screen.
public enum BodyPhotoReminderInterval: String, Sendable, CaseIterable {
    case off
    case everyTwoWeeks
    case monthly
}

/// The dates of the body photo reminder. Pure: the days and the time come from the given calendar.
public enum BodyPhotoReminderPlanner {
    /// The reminder time, in the morning: that of a usual progress photo, fasted.
    public static let hour = 9
    /// The reminders scheduled ahead: an ignored reminder comes back at the next due date, up to three times.
    public static let count = 3

    /// One period after the last photo (or after now with no photo), at 9 am, then every following period. A due date already
    /// past comes back at the next 9 am. No date when the reminder is disabled.
    public static func dates(interval: BodyPhotoReminderInterval, lastPhoto: Date?, now: Date, calendar: Calendar) -> [Date] {
        guard interval != .off else { return [] }
        let base = calendar.startOfDay(for: lastPhoto.map { min($0, now) } ?? now)
        guard let due = adding(interval, times: 1, to: base, calendar: calendar).flatMap({ atHour($0, calendar: calendar) }),
              let first = due > now ? due : nextHour(after: now, calendar: calendar) else { return [] }
        let firstDay = calendar.startOfDay(for: first)
        let planned = (0..<count).compactMap { index in
            adding(interval, times: index, to: firstDay, calendar: calendar).flatMap { atHour($0, calendar: calendar) }
        }
        return NotificationBudget.soonest(planned, for: .bodyPhoto) { $0 }
    }

    private static func adding(_ interval: BodyPhotoReminderInterval, times: Int, to day: Date, calendar: Calendar) -> Date? {
        switch interval {
        case .off: nil
        case .everyTwoWeeks: calendar.date(byAdding: .day, value: 14 * times, to: day)
        case .monthly: calendar.date(byAdding: .month, value: times, to: day)
        }
    }

    private static func atHour(_ day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
    }

    /// Today at 9 am if still ahead, otherwise tomorrow at 9 am.
    private static func nextHour(after now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        if let morning = atHour(today, calendar: calendar), morning > now { return morning }
        return calendar.date(byAdding: .day, value: 1, to: today).flatMap { atHour($0, calendar: calendar) }
    }
}

/// The body photo reminder setting, kept per device like the photos.
public protocol BodyPhotoReminderStore: Sendable {
    /// Disabled by default.
    var interval: BodyPhotoReminderInterval { get }
    func setInterval(_ interval: BodyPhotoReminderInterval)
}

/// Setting kept in `UserDefaults`. Only the suite name is kept: `UserDefaults` is not `Sendable`. The key lives in the
/// domain of the suite, which the full deletion empties entirely.
public final class UserDefaultsBodyPhotoReminderStore: BodyPhotoReminderStore {
    static let intervalKey = "pulse.bodyPhotos.reminderInterval"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var interval: BodyPhotoReminderInterval {
        defaults.string(forKey: Self.intervalKey).flatMap(BodyPhotoReminderInterval.init(rawValue:)) ?? .off
    }

    public func setInterval(_ interval: BodyPhotoReminderInterval) {
        defaults.set(interval.rawValue, forKey: Self.intervalKey)
    }
}

/// In-memory setting, for tests and previews.
public final class InMemoryBodyPhotoReminderStore: BodyPhotoReminderStore {
    private let stored: Mutex<BodyPhotoReminderInterval>

    public init(interval: BodyPhotoReminderInterval = .off) {
        stored = Mutex(interval)
    }

    public var interval: BodyPhotoReminderInterval {
        stored.withLock { $0 }
    }

    public func setInterval(_ interval: BodyPhotoReminderInterval) {
        stored.withLock { $0 = interval }
    }
}

/// The reminder to take body photos again: the setting, the notification permission and the scheduling. The Body photos
/// screen reschedules it when the setting changes and after each photo added or deleted; the return to the foreground
/// restarts it when all its due dates have passed. Schedules run one after the other through a single queue, and each
/// rereads the setting: the last request wins (« Tous les mois » then quickly « Désactivé » leaves nothing).
public struct BodyPhotoReminders: Sendable {
    private let store: any BodyPhotoReminderStore
    private let scheduler: any BodyPhotoReminderScheduling
    private let notifications: (any NotificationAuthorizing)?
    private let notificationStatus: (@Sendable () async -> NotificationAuthorizationStatus)?
    private let calendar: Calendar
    /// Shared by the copies: the app creates only one, which the screen receives through the profile environment.
    private let queue = SerialTaskQueue()

    public init(store: any BodyPhotoReminderStore, scheduler: any BodyPhotoReminderScheduling,
                notifications: (any NotificationAuthorizing)?,
                notificationStatus: (@Sendable () async -> NotificationAuthorizationStatus)? = nil, calendar: Calendar) {
        self.store = store
        self.scheduler = scheduler
        self.notifications = notifications
        self.notificationStatus = notificationStatus
        self.calendar = calendar
    }

    public var interval: BodyPhotoReminderInterval { store.interval }

    /// Saves the pace and reschedules. Enabling the reminder asks for notification permission (no effect if already granted
    /// or denied).
    public func setInterval(_ interval: BodyPhotoReminderInterval, lastPhoto: Date?, now: Date) async {
        store.setInterval(interval)
        if interval != .off { _ = await notifications?.requestAuthorization() }
        await reschedule(lastPhoto: lastPhoto, now: now)
    }

    /// Reschedules from the last photo: a photo taken pushes back the next reminder.
    public func reschedule(lastPhoto: Date?, now: Date) async {
        try? await queue.run { [store, scheduler, calendar] in
            await scheduler.replaceBodyPhotoReminders(at: BodyPhotoReminderPlanner.dates(
                interval: store.interval, lastPhoto: lastPhoto, now: now, calendar: calendar))
        }
    }

    /// At launch and on return to the foreground: an active reminder whose due dates have all passed restarts from now,
    /// without reading the photos (their dates stay in the locked section, never in the preferences).
    public func resumeIfIdle(now: Date) async {
        try? await queue.run { [store, scheduler, calendar] in
            guard store.interval != .off, await scheduler.pendingBodyPhotoReminderCount() == 0 else { return }
            await scheduler.replaceBodyPhotoReminders(at: BodyPhotoReminderPlanner.dates(
                interval: store.interval, lastPhoto: nil, now: now, calendar: calendar))
        }
    }

    /// True when Pulse notifications are off in the iOS settings: the reminder would not appear.
    public func notificationsDenied() async -> Bool {
        await notificationStatus?() == .denied
    }
}
