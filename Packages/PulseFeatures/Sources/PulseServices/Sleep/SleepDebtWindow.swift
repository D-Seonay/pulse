import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The sleep debt of the 7 nights ending on a given morning, read from the nights of the Night screen (`NightSleep`): the same
/// computation as the sleep factor of the score (`SleepDebt`). Missing nights do not count, nor do incomplete nights (under 3 h
/// recorded, `SleepGoal.isIncompleteNight`).
public enum SleepDebtWindow {
    /// `day`: local midnight of the wake-up day of the last night. `nil` when that night is unknown, or incomplete.
    public static func minutes(endingAt day: Date, nights: [NightSleep], goalMinutes: Int, calendar: Calendar) -> Int? {
        let ending = calendar.startOfDay(for: day)
        guard nights.contains(where: { night in
            calendar.isDate(night.day, inSameDayAs: ending) && !SleepGoal.isIncompleteNight(asleepMinutes: night.asleepMinutes)
        }) else { return nil }
        let window = nights.compactMap { night -> SleepDebt.Night? in
            guard let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: night.day), to: ending).day,
                  (0..<SleepDebt.windowNights).contains(age) else { return nil }
            return SleepDebt.Night(age: age, asleepMinutes: night.asleepMinutes)
        }
        return SleepDebt.minutes(nights: window, goalMinutes: goalMinutes)
    }
}
