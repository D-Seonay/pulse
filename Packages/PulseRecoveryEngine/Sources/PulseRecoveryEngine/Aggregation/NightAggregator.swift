import Foundation
import PulseDomain

/// Turns raw Apple Health samples into a `NightSample` per wake-up day (spec §6.1).
///
/// All bounds come from the calendar, never from arithmetic in seconds: the night of the clock change lasts 25 hours.
public struct NightAggregator: Sendable {
    /// Start of the night's candidate window, in hours before midnight of the wake-up day (18:00 the evening before).
    static let windowStartHours = NightWindow.startHours
    /// End of the candidate window, in hours after midnight (noon).
    static let windowEndHours = NightWindow.endHours
    /// Fallback SDNN window with no recorded sleep: from midnight to 08:00. 08:00 is also the assumed wake-up time for choosing
    /// the Apple resting heart rate sample when the night has no sleep.
    static let fallbackSDNNHours = 8
    /// The percentile of asleep heart rates that gives the night's resting heart rate: the 5th, so that one aberrant isolated
    /// measurement (a slipping watch) does not set the minimum.
    static let overnightPercentile = 0.05
    /// Plausible asleep heart rates, in bpm: below 35, even in an endurance athlete, it is almost always a slipping watch; above
    /// 200, a sensor error. Outside this range, a measurement does not count, neither for the percentile nor for the minimum
    /// number of measurements.
    static let plausibleHeartRate = 35.0...200.0
    /// The minimum number of asleep heart rate measurements to read the resting heart rate from the night; below it, the Apple
    /// sample closest to wake-up is used.
    static let overnightMinimumSamples = 5

    private let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// `heartRate`: the raw heart rate, where the night's resting heart rate comes from when it covers the sleep.
    /// The heart rate, tens of thousands of measurements on first launch, is sorted once: each night then reads only its ranges,
    /// by binary search.
    public func nights(days: [Date], sdnn: [TimedSample], restingHeartRate: [TimedSample], heartRate: [TimedSample] = [],
                       sleep: [SleepInterval]) -> [NightSample] {
        let sortedHeartRate = heartRate.sorted { $0.date < $1.date }
        return days.map { night(for: $0, sdnn: sdnn, restingHeartRate: restingHeartRate, sortedHeartRate: sortedHeartRate, sleep: sleep) }
    }

    /// `day` is local midnight of the wake-up day. The night's SDNN is the mean of the measurements taken asleep in the main
    /// block: a nap, an evening doze and awakenings are not included. With no asleep measurement, no SDNN.
    /// The resting heart rate is the lowest heart rate of the same ranges (5th percentile); without enough measurements, the Apple
    /// « FC au repos » sample closest to wake-up, kept in all cases (`appleRestingHeartRate`) so that the baseline
    /// compares values from the same source. Neither one moves through the morning without a new night.
    public func night(for day: Date, sdnn: [TimedSample], restingHeartRate: [TimedSample], heartRate: [TimedSample] = [],
                      sleep: [SleepInterval]) -> NightSample {
        night(for: day, sdnn: sdnn, restingHeartRate: restingHeartRate, sortedHeartRate: heartRate.sorted { $0.date < $1.date },
              sleep: sleep)
    }

    private func night(for day: Date, sdnn: [TimedSample], restingHeartRate: [TimedSample], sortedHeartRate heartRate: [TimedSample],
                       sleep: [SleepInterval]) -> NightSample {
        let asleep = mergedAsleepIntervals(for: day, in: sleep)
        let detail = asleep.isEmpty ? nil : NightSleepBuilder(calendar: calendar).night(for: day, sleep: sleep)
        let sdnnWindows = asleep.isEmpty ? [fallbackWindow(for: day)] : mainBlockAsleepIntervals(of: detail)
        let sdnnValues = validSDNN(sdnn, in: sdnnWindows)
        let overnight = asleep.isEmpty ? nil : overnightLowest(heartRate, in: sdnnWindows)
        let wake = detail?.wokeUp ?? hours(Self.fallbackSDNNHours, from: day)
        let nearWake = appleRestingHeartRate(nearestTo: wake, in: restingHeartRate, on: day)

        return NightSample(
            day: day,
            sdnnMs: sdnnValues.isEmpty ? nil : sdnnValues.reduce(0, +) / Double(sdnnValues.count),
            sdnnSampleCount: sdnnValues.isEmpty ? nil : sdnnValues.count,
            restingHeartRate: overnight ?? nearWake,
            restingHeartRateSource: overnight != nil ? .overnightLowest : (nearWake != nil ? .appleNearWake : nil),
            appleRestingHeartRate: nearWake,
            sleep: summary(for: day, asleepIntervals: asleep, sleep: sleep, detail: detail)
        )
    }

    // MARK: - Sleep

    private func retainedIntervals(for day: Date, in sleep: [SleepInterval]) -> [SleepInterval] {
        NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar)
    }

    private func mergedAsleepIntervals(for day: Date, in sleep: [SleepInterval]) -> [DateInterval] {
        merge(retainedIntervals(for: day, in: sleep).map { DateInterval(start: $0.start, end: $0.end) })
    }

    /// The asleep ranges of the night's main block, merged: awakenings and gaps without data are excluded.
    private func mainBlockAsleepIntervals(of night: NightSleep?) -> [DateInterval] {
        merge((night?.segments ?? []).filter { $0.stage.isAsleep }.map { DateInterval(start: $0.start, end: $0.end) })
    }

    /// The total and the deep sleep keep their calculation (they make the score); the other stages come from `NightSleepBuilder`
    /// (`detail`), which counts the same asleep and deep minutes.
    private func summary(for day: Date, asleepIntervals: [DateInterval], sleep: [SleepInterval], detail: NightSleep?) -> SleepSummary? {
        guard !asleepIntervals.isEmpty else { return nil }
        let retained = retainedIntervals(for: day, in: sleep)
        let hasStages = retained.contains { [.core, .deep, .rem].contains($0.stage) }
        let deep = merge(retained.filter { $0.stage == .deep }.map { DateInterval(start: $0.start, end: $0.end) })
        guard hasStages, let night = detail else {
            return SleepSummary(asleepMinutes: minutes(asleepIntervals), deepMinutes: hasStages ? minutes(deep) : nil)
        }
        return SleepSummary(asleepMinutes: minutes(asleepIntervals), deepMinutes: minutes(deep), coreMinutes: night.coreMinutes,
                            remMinutes: night.remMinutes, unspecifiedMinutes: night.unspecifiedMinutes,
                            awakeMinutes: night.awakeMinutes)
    }

    /// Union of intervals: sort by start, merge overlaps and contacts.
    private func merge(_ intervals: [DateInterval]) -> [DateInterval] {
        var merged: [DateInterval] = []
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    private func minutes(_ intervals: [DateInterval]) -> Int {
        Int((intervals.reduce(0) { $0 + $1.duration } / 60).rounded())
    }

    // MARK: - SDNN and resting heart rate

    private func fallbackWindow(for day: Date) -> DateInterval {
        DateInterval(start: day, end: hours(Self.fallbackSDNNHours, from: day))
    }

    /// The valid measurements that fall in one of the ranges.
    private func validSDNN(_ samples: [TimedSample], in windows: [DateInterval]) -> [Double] {
        samples
            .filter { sample in HRVBaseline.isValid(sdnnMs: sample.value) && windows.contains { $0.contains(sample.date) } }
            .map(\.value)
    }

    /// The 5th percentile of the plausible heart rates taken asleep, interpolated between the two neighboring ranks (with 10
    /// measurements, at 45% between the lowest and the next: not simply the lowest); `nil` under `overnightMinimumSamples`.
    /// `samples` is sorted by date.
    private func overnightLowest(_ samples: [TimedSample], in windows: [DateInterval]) -> Double? {
        let values = windows
            .flatMap { window in samples[firstIndex(in: samples, notBefore: window.start)...].prefix { $0.date <= window.end } }
            .map(\.value)
            .filter { Self.plausibleHeartRate.contains($0) }
            .sorted()
        guard values.count >= Self.overnightMinimumSamples else { return nil }
        let position = Self.overnightPercentile * Double(values.count - 1)
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, values.count - 1)
        return values[lower] + (position - Double(lower)) * (values[upper] - values[lower])
    }

    /// The index of the first measurement at `date` or after, in measurements sorted by date.
    private func firstIndex(in samples: [TimedSample], notBefore date: Date) -> Int {
        var low = 0
        var high = samples.count
        while low < high {
            let middle = (low + high) / 2
            if samples[middle].date < date { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// The Apple sample of the day (midnight to midnight) closest to `wake`; on a tie, the earliest.
    private func appleRestingHeartRate(nearestTo wake: Date, in samples: [TimedSample], on day: Date) -> Double? {
        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return samples
            .filter { $0.date >= day && $0.date < nextDay }
            .min { lhs, rhs in
                let left = abs(lhs.date.timeIntervalSince(wake))
                let right = abs(rhs.date.timeIntervalSince(wake))
                return left == right ? lhs.date < rhs.date : left < right
            }?
            .value
    }

    private func hours(_ hours: Int, from date: Date) -> Date {
        calendar.date(byAdding: .hour, value: hours, to: date) ?? date.addingTimeInterval(Double(hours) * 3600)
    }
}
