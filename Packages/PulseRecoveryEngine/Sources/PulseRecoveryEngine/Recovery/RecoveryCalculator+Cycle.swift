import Foundation
import PulseDomain

/// The luteal baseline (#243): in the luteal phase, the day's HRV and resting heart rate are compared to the luteal nights of
/// the last two cycles rather than to the nights before, which mix all phases. Without enough nights, the usual calculation stays.
extension RecoveryCalculator {
    /// The luteal nights needed, at least, for a luteal baseline.
    public static let lutealMinimumNights = 6
    /// The previous cycles these nights must come from, at least: a single cycle would describe that cycle, not the phase.
    public static let lutealMinimumCycles = 2
    /// The previous cycles whose nights make the baseline: the last two, no more. With all those in the history,
    /// an old phase would enter then leave the history day by day and the reference would move during a phase
    /// for no physiological reason (#278).
    public static let lutealBaselineCycles = 2
    /// At the earliest, the luteal phase of the second-to-last cycle starts this many days before the current cycle: the last
    /// counted cycle lasts at most 45 days (`CycleEstimator.countedLengths`), and the luteal phase of the one before ends the
    /// day before its start and begins 13 days before it (14 days, minus the ovulation margin). 45 + 13 = 58. An older
    /// phase comes from before a discarded cycle, most often unlogged periods: it is not that of the second-to-last
    /// cycle, and `NightHistory` would only read part of it, less and less each day.
    public static let lutealBaselineReachDays = CycleEstimator.countedLengths.upperBound + CycleEstimator.lutealLength
        - CycleEstimator.ovulationMargin

    /// The luteal phases whose nights make the baseline, from oldest to most recent: the last two among those that start at
    /// most `lutealBaselineReachDays` days before the current cycle. The choice does not move during the cycle. The night
    /// history must cover them (`NightHistory` reads them beyond its 60 days when needed).
    public static func lutealBaselinePhases(of cycle: CycleContext, calendar: Calendar) -> [ClosedRange<Date>] {
        let earliest = cycle.currentCycleStart.flatMap { calendar.date(byAdding: .day, value: -lutealBaselineReachDays, to: $0) }
        let recent = cycle.previousLutealPhases.filter { phase in earliest.map { phase.lowerBound >= $0 } ?? true }
        return Array(recent.suffix(lutealBaselineCycles))
    }

    /// A night of a previous luteal phase, with the rank of its cycle.
    struct LutealNight {
        var cycle: Int
        var night: NightSample
    }

    /// The history nights that fall in the luteal phase of one of the last two cycles; none outside the luteal phase or without
    /// a cycle.
    func lutealNights(history: [NightSample], cycle: CycleContext?) -> [LutealNight] {
        guard let cycle, cycle.phase == .luteal else { return [] }
        let phases = Self.lutealBaselinePhases(of: cycle, calendar: calendar)
        return history.compactMap { night in
            let day = calendar.startOfDay(for: night.day)
            guard let index = phases.firstIndex(where: { $0.contains(day) }) else { return nil }
            return LutealNight(cycle: index, night: night)
        }
    }

    /// True if the kept values are enough: at least 6 nights, from at least 2 cycles.
    static func isEnoughForLutealBaseline(cycles: [Int]) -> Bool {
        cycles.count >= lutealMinimumNights && Set(cycles).count >= lutealMinimumCycles
    }

    /// The valid SDNN values of the luteal nights, without those measured too little if enough remain; `nil` if they are not enough.
    func lutealHRVNights(_ luteal: [LutealNight]) -> HRVNights? {
        let valid = luteal.filter { $0.night.sdnnMs.map(HRVBaseline.isValid(sdnnMs:)) == true }
        let wellSampled = valid.filter { HRVBaseline.isWellSampled(sampleCount: $0.night.sdnnSampleCount) }
        let kept = Self.isEnoughForLutealBaseline(cycles: wellSampled.map(\.cycle)) ? wellSampled : valid
        guard Self.isEnoughForLutealBaseline(cycles: kept.map(\.cycle)) else { return nil }
        return HRVNights(values: kept.compactMap(\.night.sdnnMs), setAside: valid.count - kept.count, fromCycles: true)
    }

    /// The resting heart rate of the luteal nights read at `source`, if it is enough.
    func lutealRestingHeartRates(_ luteal: [LutealNight], source: RestingHeartRateSource?) -> [Double]? {
        let values = luteal.compactMap { item in Self.restingHeartRate(of: item.night, from: source).map { (item.cycle, $0) } }
        guard Self.isEnoughForLutealBaseline(cycles: values.map(\.0)) else { return nil }
        return values.map(\.1)
    }

    /// What the « Pourquoi » screen says about the cycle; `nil` without a cycle.
    static func cycleInsight(_ cycle: CycleContext?, hrv: HRVNights, restingHeartRate: RestingHeartRateFactor?) -> CycleInsight? {
        cycle.map {
            CycleInsight(phase: $0.phase, hrvComparedToCycles: hrv.fromCycles && hrv.used > 0,
                         restingHeartRateComparedToCycles: restingHeartRate?.fromCycles == true)
        }
    }
}

/// What the calculation says about the cycle for the « Pourquoi » screen.
public struct CycleInsight: Sendable, Equatable {
    public var phase: CyclePhase
    /// True if the day's HRV was compared to the luteal nights of the previous cycles.
    public var hrvComparedToCycles: Bool
    /// True if the day's resting heart rate was compared to the luteal nights of the previous cycles.
    public var restingHeartRateComparedToCycles: Bool

    public init(phase: CyclePhase, hrvComparedToCycles: Bool, restingHeartRateComparedToCycles: Bool) {
        self.phase = phase
        self.hrvComparedToCycles = hrvComparedToCycles
        self.restingHeartRateComparedToCycles = restingHeartRateComparedToCycles
    }
}
