import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The baseline shown on the calibration screen: HRV over 14 days, resting heart rate over 7 days, average sleep.
public struct BaselineSummary: Sendable, Equatable {
    public var hrvMeanMs: Double?
    public var hrvDeviationMs: Double?
    public var restingHeartRateMean: Double?
    public var restingHeartRateDeviation: Double?
    public var sleepMeanMinutes: Int?
    public var nightsAnalyzed: Int

    public init(hrvMeanMs: Double?, hrvDeviationMs: Double?, restingHeartRateMean: Double?, restingHeartRateDeviation: Double?,
                sleepMeanMinutes: Int?, nightsAnalyzed: Int) {
        self.hrvMeanMs = hrvMeanMs
        self.hrvDeviationMs = hrvDeviationMs
        self.restingHeartRateMean = restingHeartRateMean
        self.restingHeartRateDeviation = restingHeartRateDeviation
        self.sleepMeanMinutes = sleepMeanMinutes
        self.nightsAnalyzed = nightsAnalyzed
    }

    private static let hrvWindowDays = 14
    private static let heartRateWindowDays = 7
    private static let sleepWindowDays = 14

    /// The windows count the days before `day`: the night of `day` itself is never in them.
    public static func make(nights: [NightSample], day: Date, calendar: Calendar) -> BaselineSummary {
        let today = calendar.startOfDay(for: day)
        func within(_ days: Int) -> [NightSample] {
            nights.filter { night in
                let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: night.day), to: today).day ?? 0
                return (1...days).contains(age)
            }
        }
        let hrv = statistics(within(hrvWindowDays).compactMap(\.sdnnMs).filter(HRVBaseline.isValid(sdnnMs:)))
        let heartRate = statistics(within(heartRateWindowDays).compactMap(\.restingHeartRate))
        // An incomplete night (under 3 h recorded, #197) does not count in the average.
        let sleep = within(sleepWindowDays).compactMap { $0.sleep?.asleepMinutes }
            .filter { !SleepGoal.isIncompleteNight(asleepMinutes: $0) }
        let analyzed = nights.filter { night in
            night.sdnnMs.map(HRVBaseline.isValid(sdnnMs:)) == true || night.restingHeartRate != nil || night.sleep != nil
        }
        return BaselineSummary(
            hrvMeanMs: hrv?.mean, hrvDeviationMs: hrv?.deviation,
            restingHeartRateMean: heartRate?.mean, restingHeartRateDeviation: heartRate?.deviation,
            sleepMeanMinutes: sleep.isEmpty ? nil : Int((Double(sleep.reduce(0, +)) / Double(sleep.count)).rounded()),
            nightsAnalyzed: analyzed.count
        )
    }

    /// Sample mean and standard deviation; `nil` under two values.
    private static func statistics(_ values: [Double]) -> (mean: Double, deviation: Double)? {
        guard values.count >= 2 else { return nil }
        let count = Double(values.count)
        let mean = values.reduce(0, +) / count
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / (count - 1)
        return (mean, variance.squareRoot())
    }
}
