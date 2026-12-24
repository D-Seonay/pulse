import Foundation
import PulseDomain

extension RecoveryCalculator {
    struct PartialFactor {
        let factor: Factor
        let score: Double
        let todayValue: Double
        let baselineValue: Double?
    }

    /// The nights of the HRV baseline: those kept, and those discarded for lack of enough measurements. `fromCycles`: these are
    /// the luteal nights of the previous cycles, not those of the 14 days before.
    struct HRVNights {
        var values: [Double]
        var used: Int { values.count >= HRVBaseline.minimumNights ? values.count : 0 }
        var setAside: Int
        var fromCycles = false
    }

    /// The HRV factor (absent without baseline or without a valid SDNN), the calibration state and the baseline nights.
    struct HRVFactor {
        var score: PartialFactor?
        var calibration: CalibrationState
        var nights: HRVNights
    }

    // MARK: - VFC

    /// The baseline comes from the valid nights of the 14 days before (or, in the luteal phase, from the luteal nights of the
    /// previous cycles when they are enough); calibration, from those of the 28 days before: ready from 14 valid nights, otherwise
    /// in progress with that number of nights (13 at most). Calibration counts all valid nights, even little measured ones: the
    /// rule of #111 does not change, and the cycle does not touch it.
    func hrvFactor(day: Date, today: NightSample, history: [NightSample], cycle: CycleContext? = nil) -> HRVFactor {
        let selection = hrvSelection(day: day, history: history, cycle: cycle)
        let calibrationNights = validSDNN(nights(of: history, before: day, days: Self.calibrationWindowDays)).count
        let calibration: CalibrationState = calibrationNights < Self.calibrationNights ? .calibrating(nights: calibrationNights) : .ready

        guard let baseline = HRVBaseline(sdnnValuesMs: selection.values),
              let sdnn = today.sdnnMs, HRVBaseline.isValid(sdnnMs: sdnn) else {
            return HRVFactor(score: nil, calibration: calibration, nights: selection)
        }
        let factor = PartialFactor(factor: .hrv, score: HRVScorer.score(zScore: baseline.zScore(sdnnMs: sdnn)),
                                   todayValue: sdnn, baselineValue: baseline.typicalSDNNMs)
        return HRVFactor(score: factor, calibration: calibration, nights: selection)
    }

    /// The luteal nights of the previous cycles if the day's phase is luteal and they are enough; otherwise those of the 14 days
    /// before (`hrvNights`).
    func hrvSelection(day: Date, history: [NightSample], cycle: CycleContext?) -> HRVNights {
        lutealHRVNights(lutealNights(history: history, cycle: cycle)) ?? hrvNights(day: day, history: history)
    }

    /// The valid nights of the 14 days before, without those with fewer than `HRVBaseline.minimumSamplesPerNight` measurements. If
    /// not enough nights remain for a baseline, all valid nights are used and none is discarded: a watch
    /// that measures only once a night keeps its HRV.
    func hrvNights(day: Date, history: [NightSample]) -> HRVNights {
        let window = nights(of: history, before: day, days: Self.hrvWindowDays)
            .filter { $0.sdnnMs.map(HRVBaseline.isValid(sdnnMs:)) == true }
        let wellSampled = window.filter { HRVBaseline.isWellSampled(sampleCount: $0.sdnnSampleCount) }
        guard wellSampled.count >= HRVBaseline.minimumNights else {
            return HRVNights(values: validSDNN(window), setAside: 0)
        }
        return HRVNights(values: validSDNN(wellSampled), setAside: window.count - wellSampled.count)
    }

    private func validSDNN(_ nights: [NightSample]) -> [Double] {
        nights.compactMap(\.sdnnMs).filter { HRVBaseline.isValid(sdnnMs: $0) }
    }

    // MARK: - Resting heart rate

    /// The resting heart rate that counts and where it comes from. `fromCycles`: compared to the luteal nights of the previous cycles.
    struct RestingHeartRateFactor {
        var score: PartialFactor
        var source: RestingHeartRateSource?
        var fromCycles = false
    }

    /// The reference is the average of the 7 days before, always read from the same source as the day's value: a nightly minimum
    /// against nightly minima, an Apple sample against the Apple samples of the same nights (kept even when the night has its
    /// minimum). A « FC la plus basse » night without enough nights of the same source is compared by its Apple sample; without
    /// `restingHeartRateMinimumValues` comparable values, no factor: better an absent factor than a source gap.
    /// In the luteal phase, the reference is first the average of the luteal nights of the previous cycles, of the same source,
    /// when they are enough: the lowest heart rate of the night is kept only 10 days, a night that has it is then compared by its
    /// Apple sample.
    func restingHeartRateFactor(day: Date, today: NightSample, history: [NightSample],
                                cycle: CycleContext? = nil) -> RestingHeartRateFactor? {
        let window = nights(of: history, before: day, days: Self.restingHeartRateWindowDays)
        var sources: [RestingHeartRateSource?] = [today.restingHeartRateSource]
        if today.restingHeartRateSource == .overnightLowest { sources.append(.appleNearWake) }
        let luteal = lutealNights(history: history, cycle: cycle)
        if !luteal.isEmpty {
            for source in sources {
                guard let bpm = Self.restingHeartRate(of: today, from: source),
                      let reference = lutealRestingHeartRates(luteal, source: source) else { continue }
                let mean = reference.reduce(0, +) / Double(reference.count)
                let factor = PartialFactor(factor: .restingHeartRate, score: RHRScorer.score(todayBpm: bpm, baselineMeanBpm: mean),
                                           todayValue: bpm, baselineValue: mean)
                return RestingHeartRateFactor(score: factor, source: source, fromCycles: true)
            }
        }
        for source in sources {
            guard let bpm = Self.restingHeartRate(of: today, from: source) else { continue }
            let reference = window.compactMap { Self.restingHeartRate(of: $0, from: source) }
            guard reference.count >= Self.restingHeartRateMinimumValues else { continue }
            let mean = reference.reduce(0, +) / Double(reference.count)
            let factor = PartialFactor(factor: .restingHeartRate, score: RHRScorer.score(todayBpm: bpm, baselineMeanBpm: mean),
                                       todayValue: bpm, baselineValue: mean)
            return RestingHeartRateFactor(score: factor, source: source)
        }
        return nil
    }

    /// The night's resting heart rate read at `source`; without a known source (fixtures), that of nights without a source.
    static func restingHeartRate(of night: NightSample, from source: RestingHeartRateSource?) -> Double? {
        switch source {
        case .overnightLowest:
            night.restingHeartRateSource == .overnightLowest ? night.restingHeartRate : nil
        case .appleNearWake:
            night.appleRestingHeartRate ?? (night.restingHeartRateSource == .appleNearWake ? night.restingHeartRate : nil)
        case nil:
            night.restingHeartRateSource == nil ? night.restingHeartRate : nil
        }
    }

    // MARK: - Sleep

    /// 70% the last night (`SleepScorer`), 30% the 7-night debt (`SleepDebt`), the last one included. An incomplete last
    /// night (`SleepGoal.isIncompleteNight`, under 3 h recorded) counts as a night without data: no factor, no
    /// debt; the week's incomplete nights leave the debt (`SleepDebt.minutes`).
    func sleepFactor(day: Date, today: NightSample, history: [NightSample],
                     goalMinutes: Int) -> (score: PartialFactor?, debtMinutes: Int?) {
        guard let sleep = today.sleep, !SleepGoal.isIncompleteNight(asleepMinutes: sleep.asleepMinutes) else { return (nil, nil) }
        let lastNight = SleepScorer.score(asleepMinutes: sleep.asleepMinutes, deepMinutes: sleep.deepMinutes, targetMinutes: goalMinutes)
        let previous = nights(of: history, before: day, days: SleepDebt.windowNights - 1).compactMap { night -> SleepDebt.Night? in
            guard let asleep = night.sleep?.asleepMinutes, let age = offset(from: night, to: day) else { return nil }
            return SleepDebt.Night(age: age, asleepMinutes: asleep)
        }
        let debt = SleepDebt.minutes(nights: [SleepDebt.Night(age: 0, asleepMinutes: sleep.asleepMinutes)] + previous,
                                     goalMinutes: goalMinutes)
        let debtScore = SleepDebt.score(debtMinutes: debt, goalMinutes: goalMinutes)
        let score = SleepDebt.sleepFactor(lastNightScore: lastNight, debtScore: debtScore)
        return (PartialFactor(factor: .sleep, score: score, todayValue: Double(sleep.asleepMinutes), baselineValue: nil), debt)
    }
}
