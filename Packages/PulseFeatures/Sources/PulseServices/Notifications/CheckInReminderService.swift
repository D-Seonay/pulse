import Foundation
import PulseDomain
import Synchronization

/// The check-in reminder setting, kept per device (outside the synced profile, like the body photo reminder).
public protocol CheckInReminderStore: Sendable {
    var settings: CheckInReminderSettings { get }
    func save(_ settings: CheckInReminderSettings)
}

/// Setting kept in `UserDefaults`, in the suite that the full deletion empties. Only the suite name is kept:
/// `UserDefaults` is not `Sendable`.
public final class UserDefaultsCheckInReminderStore: CheckInReminderStore {
    static let disabledKey = "pulse.checkInReminder.disabled"
    static let minutesKey = "pulse.checkInReminder.minutes"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var settings: CheckInReminderSettings {
        CheckInReminderSettings(enabled: !defaults.bool(forKey: Self.disabledKey),
                                chosenMinutes: defaults.object(forKey: Self.minutesKey) as? Int)
    }

    public func save(_ settings: CheckInReminderSettings) {
        defaults.set(!settings.enabled, forKey: Self.disabledKey)
        if let minutes = settings.chosenMinutes {
            defaults.set(minutes, forKey: Self.minutesKey)
        } else {
            defaults.removeObject(forKey: Self.minutesKey)
        }
    }
}

/// In-memory setting, for tests and previews.
public final class InMemoryCheckInReminderStore: CheckInReminderStore {
    private let stored: Mutex<CheckInReminderSettings>

    public init(settings: CheckInReminderSettings = CheckInReminderSettings()) {
        stored = Mutex(settings)
    }

    public var settings: CheckInReminderSettings { stored.withLock { $0 } }

    public func save(_ settings: CheckInReminderSettings) {
        stored.withLock { $0 = settings }
    }
}

/// The daily check-in reminder for users without a watch (`CheckInReminderRule`): reads the setting, the latest watch
/// measurements from the Apple Health cache, the day's check-in and score and the usual wake times, then hands the
/// reminders back to the scheduler. Rescheduled on each run of the day (foreground and background) and after a check-in.
/// Recomputations run one after the other and each rereads everything: the last request wins.
public struct CheckInReminderService: Sendable {
    /// The days of watch measurements reread: beyond that, nothing changes anymore.
    static let watchWindowDays = 30

    private let store: any CheckInReminderStore
    private let profiles: any ProfileRepository
    private let recovery: any RecoveryRepository
    private let cache: any HealthSampleCache
    private let bedtime: HabitualBedtimeReader
    private let scheduler: any CheckInReminderScheduling
    private let notifications: (any NotificationAuthorizing)?
    private let saveCheckIn: @Sendable (CheckInAnswers) async throws -> Void
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    private let queue = SerialTaskQueue()

    public init(store: any CheckInReminderStore, profiles: any ProfileRepository, recovery: any RecoveryRepository,
                cache: any HealthSampleCache, scheduler: any CheckInReminderScheduling, notifications: (any NotificationAuthorizing)?,
                saveCheckIn: @escaping @Sendable (CheckInAnswers) async throws -> Void, calendar: Calendar,
                now: @escaping @Sendable () -> Date) {
        self.store = store
        self.profiles = profiles
        self.recovery = recovery
        self.cache = cache
        self.bedtime = HabitualBedtimeReader(cache: cache, calendar: calendar)
        self.scheduler = scheduler
        self.notifications = notifications
        self.saveCheckIn = saveCheckIn
        self.calendar = calendar
        self.now = now
    }

    public var settings: CheckInReminderSettings { store.settings }

    /// Turns the reminder on or off. Turning it on asks for notification permission (no effect if already granted or
    /// denied).
    public func setEnabled(_ enabled: Bool) async {
        var settings = store.settings
        settings.enabled = enabled
        store.save(settings)
        if enabled { _ = await notifications?.requestAuthorization() }
        await reschedule()
    }

    /// Chooses the reminder time; `nil`: at the usual wake time.
    public func setChosenMinutes(_ minutes: Int?) async {
        var settings = store.settings
        settings.chosenMinutes = minutes
        store.save(settings)
        await reschedule()
    }

    /// A quick answer tapped on the notification of day `day`: saves the check-in and reschedules. Returns false, writing
    /// nothing, for the notification of another day (an answer after midnight) or a check-in that could not be saved; the
    /// reminders are rescheduled in all cases, which extends their sequence.
    @discardableResult
    public func answer(_ quick: CheckInQuickAnswer, day: Date) async -> Bool {
        var saved = false
        if calendar.isDate(day, inSameDayAs: now()) {
            saved = (try? await saveCheckIn(quick.answers)) != nil
        }
        await reschedule()
        return saved
    }

    /// Recomputes the reminders. An unreadable profile, cache or scores leave the pending reminders in place.
    public func reschedule() async {
        try? await queue.run { await self.replaceReminders() }
    }

    // MARK: - Internal

    private func replaceReminders() async {
        let now = now()
        guard let context = await context(now: now) else { return }
        let settings = store.settings
        let reminders = CheckInReminderRule.reminders(settings: settings, context: context, now: now, calendar: calendar)
        // The reminder already received only leaves the notification center once useless, not because its time has passed: a
        // background reschedule (unlock, Apple Health delivery) does not erase it before it is answered.
        let neededToday = CheckInReminderRule.isNeededToday(settings: settings, context: context, now: now, calendar: calendar)
        await scheduler.replaceCheckInReminders(with: reminders, clearDelivered: !neededToday)
    }

    private func context(now: Date) async -> CheckInReminderContext? {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let watchStart = calendar.date(byAdding: .day, value: -Self.watchWindowDays, to: today) else { return nil }
        do {
            let profile = try await profiles.load()
            let hrv = try await cache.samples(kind: .sdnn, from: watchStart, to: tomorrow)
            let resting = try await cache.samples(kind: .restingHeartRate, from: watchStart, to: tomorrow)
            let checkIns = try await recovery.checkIns(from: today, to: tomorrow)
            let scores = try await recovery.dailyRecoveries(from: today, to: tomorrow)
            let plan = SleepPlan(profile: profile, wokeUp: await bedtime.nights(now: now).map(\.wokeUp), calendar: calendar)
            return CheckInReminderContext(
                lastWatchSample: (hrv + resting).map(\.start).max(), onboardingCompletedAt: profile?.onboardingCompletedAt,
                doneToday: !checkIns.isEmpty || scores.contains { !$0.isEstimated }, weekdayWake: plan.wakeMinutes(weekend: false),
                weekendWake: plan.wakeMinutes(weekend: true))
        } catch {
            return nil
        }
    }
}
