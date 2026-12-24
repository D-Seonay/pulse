import Foundation
import PulseDomain
import PulseRecoveryEngine

/// What the « Pourquoi » screen says about the day's computation, reread on the fly from the nights: HRV baseline nights
/// (and discarded ones), source of the resting heart rate, sleep debt. Nothing is saved: after the noon freeze, the reading
/// follows the cached nights, not the frozen score. With `cycle`, it also gives the luteal phase and what it changed (#243).
public enum TodayInsight {
    public static func make(nights: [NightSample], now: Date, sleepGoalMinutes: Int, cycle: CycleContext? = nil,
                            calendar: Calendar) -> RecoveryInsight {
        let day = calendar.startOfDay(for: now)
        let tonight = nights.first { calendar.isDate($0.day, inSameDayAs: day) }
            ?? NightSample(day: day, sdnnMs: nil, restingHeartRate: nil, sleep: nil)
        let history = nights.filter { !calendar.isDate($0.day, inSameDayAs: day) }
        return RecoveryCalculator(calendar: calendar)
            .insight(day: day, today: tonight, history: history, sleepGoalMinutes: sleepGoalMinutes, cycle: cycle)
    }
}
