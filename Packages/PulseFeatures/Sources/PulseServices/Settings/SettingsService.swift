import Foundation
import PulseDomain

public enum SettingsError: Error, Equatable {
    case noProfile
    case invalidHeight
    case invalidIncrement
    case invalidRest
    case invalidDeadline
    case invalidPlates
    case invalidSleepGoal
    case invalidWakeTime
    case invalidBedtimeLead
}

/// The single write point for the profile settings (spec M7 §15): normalizes, validates, writes only if the profile
/// changed, then notifies the app so it reschedules what depends on it (morning notifications, supplement reminders, widgets).
public struct SettingsService: Sendable {
    public static let restChoices = [60, 90, 120, 180]
    public static let heightRange = HeightLimits.centimeters
    /// Minutes after midnight: from 06:00 to 12:00.
    public static let deadlineRange = 360...720
    /// Usual wake-up time, in minutes after midnight: from 04:00 to 12:00, in 5 min steps.
    public static let wakeRange = 240...720
    public static let wakeStepMinutes = 5
    /// How far ahead of the target bedtime the bedtime reminder fires, in minutes.
    public static let bedtimeLeadChoices = [15, 30, 45, 60]
    /// Sleep goal durations offered: from 6 h to 10 h in quarter-hour steps.
    public static let sleepGoalChoices = Array(stride(from: SleepGoal.range.lowerBound, through: SleepGoal.range.upperBound,
                                                      by: SleepGoal.stepMinutes))

    private let profiles: any ProfileRepository
    private let now: @Sendable () -> Date
    private let onChange: @Sendable (UserProfile, UserProfile) async -> Void
    /// Quick updates from the Settings screen notify the app in the order of their writes.
    private let queue = SerialTaskQueue()

    /// `onChange(ancien, nouveau)` fires after each successful write; this is where the app reschedules.
    public init(profiles: any ProfileRepository, now: @escaping @Sendable () -> Date,
                onChange: @escaping @Sendable (UserProfile, UserProfile) async -> Void) {
        self.profiles = profiles
        self.now = now
        self.onChange = onChange
    }

    public func load() async throws -> UserProfile {
        guard let profile = try await profiles.load() else { throw SettingsError.noProfile }
        return profile
    }

    /// Applies `change` to a copy of the profile, normalizes, validates, and saves (with `updatedAt = now()`) only if something
    /// changed. A validation error writes nothing and calls nothing; an unchanged profile is returned as is. Only the modified
    /// fields are validated: a value already stored out of bounds (a height read from Health) does not block another setting.
    /// Each call runs in full (write, `onChange`) before the next; the write goes through `ProfileRepository.update`,
    /// so a write from elsewhere (weight, plates, active program) is neither overwritten nor lost.
    @discardableResult
    public func update(_ change: @escaping @Sendable (inout UserProfile) -> Void) async throws -> UserProfile {
        try await queue.run {
            let stamp = now()
            let result = try await profiles.update { profile in
                let old = profile
                change(&profile)
                Self.normalize(&profile)
                try Self.validate(profile, against: old)
                if profile == old { return }
                profile.updatedAt = stamp
            }
            guard let result else { throw SettingsError.noProfile }
            if result.didChange {
                await onChange(result.before, result.after)
            }
            return result.after
        }
    }

    /// First name trimmed (empty: absent), positive plates sorted from heaviest to lightest, like `ActiveSessionService.savePlates`.
    private static func normalize(_ profile: inout UserProfile) {
        if let name = profile.firstName?.trimmingCharacters(in: .whitespacesAndNewlines) {
            profile.firstName = name.isEmpty ? nil : name
        }
        profile.availablePlatesKg = profile.availablePlatesKg.filter { $0 > 0 }.sorted(by: >)
    }

    private static func validate(_ profile: UserProfile, against old: UserProfile) throws {
        if profile.heightCm != old.heightCm, let height = profile.heightCm, !heightRange.contains(height) {
            throw SettingsError.invalidHeight
        }
        if profile.upperIncrementKg != old.upperIncrementKg || profile.lowerIncrementKg != old.lowerIncrementKg {
            guard profile.upperIncrementKg > 0, profile.lowerIncrementKg > 0 else { throw SettingsError.invalidIncrement }
        }
        if profile.defaultRestSeconds != old.defaultRestSeconds, !restChoices.contains(profile.defaultRestSeconds) {
            throw SettingsError.invalidRest
        }
        if profile.morningScoreDeadlineMinutes != old.morningScoreDeadlineMinutes,
           let deadline = profile.morningScoreDeadlineMinutes, !deadlineRange.contains(deadline) {
            throw SettingsError.invalidDeadline
        }
        try validateSleep(profile, against: old)
        let bars = BarType.allCases.map(profile.barWeightKg(for:))
        if bars != BarType.allCases.map(old.barWeightKg(for:)) || profile.availablePlatesKg != old.availablePlatesKg {
            guard bars.allSatisfy({ $0 > 0 }), !profile.availablePlatesKg.isEmpty else { throw SettingsError.invalidPlates }
        }
    }

    private static func validateSleep(_ profile: UserProfile, against old: UserProfile) throws {
        if profile.sleepGoalMinutes != old.sleepGoalMinutes, let goal = profile.sleepGoalMinutes,
           !sleepGoalChoices.contains(goal) {
            throw SettingsError.invalidSleepGoal
        }
        if profile.weekdayWakeMinutes != old.weekdayWakeMinutes, let wake = profile.weekdayWakeMinutes, !isValidWake(wake) {
            throw SettingsError.invalidWakeTime
        }
        if profile.weekendWakeMinutes != old.weekendWakeMinutes, let wake = profile.weekendWakeMinutes, !isValidWake(wake) {
            throw SettingsError.invalidWakeTime
        }
        if profile.bedtimeReminderLeadMinutes != old.bedtimeReminderLeadMinutes,
           let lead = profile.bedtimeReminderLeadMinutes, !bedtimeLeadChoices.contains(lead) {
            throw SettingsError.invalidBedtimeLead
        }
    }

    private static func isValidWake(_ minutes: Int) -> Bool {
        wakeRange.contains(minutes) && minutes % wakeStepMinutes == 0
    }
}
