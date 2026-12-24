import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

@Suite struct NightAggregatorTests {
    let aggregator = NightAggregator(calendar: TestCalendar.paris)
    let day = TestCalendar.day(2026, 11, 20)
    let d = TestCalendar.date

    /// Night of 19 to 20 November: 450 min asleep including 90 deep, one awake break of 10 min.
    var typicalSleep: [SleepInterval] {
        [SleepInterval(start: d(2026, 11, 19, 23, 10), end: d(2026, 11, 20, 1, 0), stage: .core),
         .init(start: d(2026, 11, 20, 1, 0), end: d(2026, 11, 20, 2, 30), stage: .deep),
         .init(start: d(2026, 11, 20, 2, 30), end: d(2026, 11, 20, 3, 30), stage: .rem),
         .init(start: d(2026, 11, 20, 3, 30), end: d(2026, 11, 20, 3, 40), stage: .awake),
         .init(start: d(2026, 11, 20, 3, 40), end: d(2026, 11, 20, 6, 50), stage: .core)]
    }

    var typicalSDNN: [TimedSample] {
        [TimedSample(date: d(2026, 11, 19, 22, 0), value: 40), .init(date: d(2026, 11, 20, 0, 30), value: 48),
         .init(date: d(2026, 11, 20, 2, 0), value: 52), .init(date: d(2026, 11, 20, 5, 0), value: 50),
         .init(date: d(2026, 11, 20, 9, 0), value: 70)]
    }

    @Test func typicalNight() {
        let rhr = [TimedSample(date: d(2026, 11, 20, 10, 0), value: 49)]
        let n = aggregator.night(for: day, sdnn: typicalSDNN, restingHeartRate: rhr, sleep: typicalSleep)
        #expect(n == NightSample(day: day, sdnnMs: 50, sdnnSampleCount: 3, restingHeartRate: 49,
                                 restingHeartRateSource: .appleNearWake, appleRestingHeartRate: 49, sleep: typicalSummary))
    }

    @Test func noSleepFallsBackToMidnightToEight() {
        let sdnn = [TimedSample(date: d(2026, 11, 20, 0, 30), value: 48), .init(date: d(2026, 11, 20, 5, 0), value: 50),
                    .init(date: d(2026, 11, 20, 9, 0), value: 70)]
        let n = aggregator.night(for: day, sdnn: sdnn, restingHeartRate: [], sleep: [])
        #expect(n.sdnnMs == 49)
        #expect(n.sleep == nil)
        #expect(n.restingHeartRate == nil)
    }

    /// A doze in front of the TV at 19:00, the night at 23:10: neither the measurement taken during the doze, nor the one
    /// from the awake evening, enters the night's mean.
    @Test func eveningDozeAndWakingEveningStayOutOfTheMean() {
        let doze = SleepInterval(start: d(2026, 11, 19, 19, 0), end: d(2026, 11, 19, 19, 30), stage: .core)
        let sdnn = typicalSDNN + [TimedSample(date: d(2026, 11, 19, 19, 15), value: 80), .init(date: d(2026, 11, 19, 21, 0), value: 90)]
        let n = aggregator.night(for: day, sdnn: sdnn, restingHeartRate: [], sleep: typicalSleep + [doze])
        #expect(n.sdnnMs == 50)
        #expect(n.sleep?.asleepMinutes == 480, "L'assoupissement reste compté dans le sommeil")
    }

    /// A nap at 10:00: the measurement from the awake morning and the one from the nap stay out of the mean.
    @Test func morningNapAndWakingMorningStayOutOfTheMean() {
        let nap = SleepInterval(start: d(2026, 11, 20, 10, 0), end: d(2026, 11, 20, 10, 40), stage: .core)
        let sdnn = typicalSDNN + [TimedSample(date: d(2026, 11, 20, 10, 20), value: 95)]
        let n = aggregator.night(for: day, sdnn: sdnn, restingHeartRate: [], sleep: typicalSleep + [nap])
        #expect(n.sdnnMs == 50)
    }

    /// A measurement taken during the 03:30 wake-up, or in a gap without data in the main block, is not an asleep measurement.
    @Test func samplesWhileAwakeInsideTheMainBlockAreIgnored() {
        let awake = TimedSample(date: d(2026, 11, 20, 3, 35), value: 100)
        let n = aggregator.night(for: day, sdnn: typicalSDNN + [awake], restingHeartRate: [], sleep: typicalSleep)
        #expect(n.sdnnMs == 50)

        let withGap = [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 2, 0), stage: .asleepUnspecified),
                       .init(start: d(2026, 11, 20, 2, 30), end: d(2026, 11, 20, 7, 0), stage: .asleepUnspecified)]
        let sdnn = [TimedSample(date: d(2026, 11, 20, 1, 0), value: 44), .init(date: d(2026, 11, 20, 2, 15), value: 100),
                    .init(date: d(2026, 11, 20, 4, 0), value: 56)]
        #expect(aggregator.night(for: day, sdnn: sdnn, restingHeartRate: [], sleep: withGap).sdnnMs == 50)
    }

    /// No measurement during sleep in the main block: the night has no SDNN, even with measurements around it.
    @Test func noSampleWhileAsleepInTheMainBlockGivesNoSDNN() {
        let doze = SleepInterval(start: d(2026, 11, 19, 19, 0), end: d(2026, 11, 19, 19, 30), stage: .core)
        let sdnn = [TimedSample(date: d(2026, 11, 19, 19, 15), value: 80), .init(date: d(2026, 11, 19, 21, 0), value: 90),
                    .init(date: d(2026, 11, 20, 3, 35), value: 100), .init(date: d(2026, 11, 20, 7, 30), value: 70)]
        let n = aggregator.night(for: day, sdnn: sdnn, restingHeartRate: [], sleep: typicalSleep + [doze])
        #expect(n.sdnnMs == nil)
        #expect(n.sleep != nil)
    }

    @Test func unspecifiedSleepHasNoDeepMinutes() {
        let sleep = [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .asleepUnspecified)]
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: [], sleep: sleep)
        #expect(n.sleep == SleepSummary(asleepMinutes: 480, deepMinutes: nil))
    }

    @Test func overlappingSourcesAreMergedNotSummed() {
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: [], sleep: typicalSleep + typicalSleep)
        #expect(n.sleep == typicalSummary)
    }

    /// The summary of `typicalSleep`: 300 min light, 90 deep, 60 REM, 10 awake.
    var typicalSummary: SleepSummary {
        SleepSummary(asleepMinutes: 450, deepMinutes: 90, coreMinutes: 300, remMinutes: 60, unspecifiedMinutes: 0, awakeMinutes: 10)
    }

    /// The Night screen's engine and the score's engine count the same asleep and deep minutes for the same night.
    @Test func builderAgreesWithAggregatorOnTotals() {
        let builder = NightSleepBuilder(calendar: TestCalendar.paris)
        let wakeDayDST = TestCalendar.day(2026, 10, 25)
        let fixtures: [(day: Date, sleep: [SleepInterval])] = [
            (day, typicalSleep),
            (day, typicalSleep + typicalSleep),
            (day, [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .core),
                   .init(start: d(2026, 11, 20, 1, 0), end: d(2026, 11, 20, 2, 0), stage: .deep),
                   .init(start: d(2026, 11, 19, 22, 30), end: d(2026, 11, 20, 7, 0), stage: .asleepUnspecified)]),
            (day, [SleepInterval(start: d(2026, 11, 19, 18, 5), end: d(2026, 11, 19, 18, 30), stage: .core),
                   .init(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .core)]),
            (day, [SleepInterval(start: d(2026, 11, 20, 1, 0).addingTimeInterval(30), end: d(2026, 11, 20, 1, 30), stage: .deep),
                   .init(start: d(2026, 11, 20, 1, 30), end: d(2026, 11, 20, 2, 0).addingTimeInterval(30), stage: .rem),
                   .init(start: d(2026, 11, 20, 2, 0).addingTimeInterval(30), end: d(2026, 11, 20, 2, 30), stage: .core)]),
            (day, [SleepInterval(start: d(2026, 11, 19, 23, 0), end: d(2026, 11, 20, 7, 0), stage: .asleepUnspecified)]),
            (wakeDayDST, [SleepInterval(start: d(2026, 10, 24, 23, 0), end: d(2026, 10, 25, 7, 0), stage: .core)])
        ]
        for fixture in fixtures {
            let summary = aggregator.night(for: fixture.day, sdnn: [], restingHeartRate: [], sleep: fixture.sleep).sleep
            let night = builder.night(for: fixture.day, sleep: fixture.sleep)
            #expect(summary?.asleepMinutes == night?.asleepMinutes)
            if night?.hasStages == true {
                #expect(summary?.deepMinutes == night?.deepMinutes)
            }
        }
    }

    @Test func dstNightUsesCalendar() {
        // Night of 24 to 25 October 2026: back to winter time, 03:00 → 02:00. The night lasts 9 real hours.
        let wakeDay = TestCalendar.day(2026, 10, 25)
        let bedtime = d(2026, 10, 24, 23, 0)
        let sleep = [SleepInterval(start: bedtime, end: d(2026, 10, 25, 7, 0), stage: .core)]
        let sdnn = [TimedSample(date: bedtime.addingTimeInterval(3.5 * 3600), value: 55)] // 02:30 winter time
        let n = aggregator.night(for: wakeDay, sdnn: sdnn, restingHeartRate: [], sleep: sleep)
        #expect(n.sleep?.asleepMinutes == 540)
        #expect(n.sdnnMs == 55)
    }

    @Test func outOfRangeSDNNIgnored() {
        let junk = [TimedSample(date: d(2026, 11, 20, 3, 0), value: 0), .init(date: d(2026, 11, 20, 3, 10), value: 350)]
        let valid = TimedSample(date: d(2026, 11, 20, 3, 20), value: 50)
        #expect(aggregator.night(for: day, sdnn: junk + [valid], restingHeartRate: [], sleep: []).sdnnMs == 50)
        #expect(aggregator.night(for: day, sdnn: junk, restingHeartRate: [], sleep: []).sdnnMs == nil)
    }

    @Test func restingHeartRateOutsideDayIsNil() {
        let rhr = [TimedSample(date: d(2026, 11, 19, 23, 0), value: 49)]
        #expect(aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, sleep: []).restingHeartRate == nil)
    }

    /// Without sleep, the Apple sample nearest to 08:00: a late-morning update does not replace the morning one.
    @Test func restingHeartRateWithoutSleepTakesTheSampleNearestEight() {
        let rhr = [TimedSample(date: d(2026, 11, 20, 8, 0), value: 51), .init(date: d(2026, 11, 20, 10, 0), value: 49)]
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, sleep: [])
        #expect(n.restingHeartRate == 51)
        #expect(n.restingHeartRateSource == .appleNearWake)
    }

    /// Wake-up is at 06:50: the 07:30 sample wins over the 11:45 one, written after a walk or a coffee.
    @Test func restingHeartRateFallbackTakesTheSampleNearestWake() {
        let rhr = [TimedSample(date: d(2026, 11, 20, 7, 30), value: 52), .init(date: d(2026, 11, 20, 11, 45), value: 60)]
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, sleep: typicalSleep)
        #expect(n.restingHeartRate == 52)
        #expect(n.restingHeartRateSource == .appleNearWake)
    }

    /// One measurement every 10 minutes during sleep, from 23:10 to 06:50, plus an outlier at 30 bpm and lower awake
    /// measurements outside the block: the resting heart rate is the 5th percentile of the asleep measurements.
    @Test func restingHeartRateIsTheOvernightFifthPercentile() {
        var heartRate = stride(from: 0, to: 460, by: 10).map { minutes in
            TimedSample(date: d(2026, 11, 19, 23, 10).addingTimeInterval(Double(minutes) * 60), value: 52 + Double(minutes % 30) / 10)
        }
        heartRate.append(TimedSample(date: d(2026, 11, 20, 3, 35), value: 40)) // pendant l'éveil de 03:30 à 03:40
        heartRate.append(TimedSample(date: d(2026, 11, 20, 2, 5), value: 30)) // mesure aberrante, endormi
        heartRate.append(TimedSample(date: d(2026, 11, 20, 9, 0), value: 45)) // après le réveil
        let rhr = [TimedSample(date: d(2026, 11, 20, 7, 30), value: 58)]
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, heartRate: heartRate, sleep: typicalSleep)
        #expect(n.restingHeartRate == 52)
        #expect(n.restingHeartRateSource == .overnightLowest)
        #expect(n.appleRestingHeartRate == 58, "L'échantillon Apple reste, pour comparer une nuit trop peu mesurée")
    }

    @Test func tooFewOvernightHeartRatesFallBackToApple() {
        let heartRate = (0..<4).map { TimedSample(date: d(2026, 11, 20, 1 + $0, 0), value: 50) }
        let rhr = [TimedSample(date: d(2026, 11, 20, 7, 30), value: 55)]
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, heartRate: heartRate, sleep: typicalSleep)
        #expect(n.restingHeartRate == 55)
        #expect(n.restingHeartRateSource == .appleNearWake)
    }

    /// Ten asleep measurements from 50 to 59 and one at 30 bpm (slipping watch): outside the plausible range, it does not make
    /// the resting heart rate of the next 7 days. With so few measurements, the 5th percentile interpolates between the two lowest.
    @Test func implausibleHeartRatesAreIgnored() {
        var heartRate = (0..<10).map { index in
            TimedSample(date: d(2026, 11, 20, 0, 0).addingTimeInterval(Double(index) * 1200), value: 50 + Double(index))
        }
        heartRate.append(TimedSample(date: d(2026, 11, 20, 4, 0), value: 30))
        heartRate.append(TimedSample(date: d(2026, 11, 20, 4, 10), value: 230))
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: [], heartRate: heartRate, sleep: typicalSleep)
        #expect(abs((n.restingHeartRate ?? 0) - 50.45) < 1e-9) // 50 + 0,45 × (51 − 50), rang 0,05 × (10 − 1)
    }

    @Test func implausibleHeartRatesDoNotCountTowardsTheMinimum() {
        let heartRate = (0..<4).map { TimedSample(date: d(2026, 11, 20, 1 + $0, 0), value: 50) }
            + [TimedSample(date: d(2026, 11, 20, 5, 30), value: 20)]
        let rhr = [TimedSample(date: d(2026, 11, 20, 7, 30), value: 55)]
        let n = aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, heartRate: heartRate, sleep: typicalSleep)
        #expect(n.restingHeartRateSource == .appleNearWake)
    }

    /// `nights` sorts the heart rate once and for all: the result does not depend on the order of the measurements.
    @Test func nightsReadUnsortedHeartRates() {
        let heartRate = (0..<10).map { TimedSample(date: d(2026, 11, 20, 0, 0).addingTimeInterval(Double($0) * 1800), value: 50) }
        let sorted = aggregator.nights(days: [day], sdnn: [], restingHeartRate: [], heartRate: heartRate, sleep: typicalSleep)
        let shuffled = aggregator.nights(days: [day], sdnn: [], restingHeartRate: [], heartRate: heartRate.reversed(),
                                         sleep: typicalSleep)
        #expect(sorted == shuffled)
        #expect(sorted.first?.restingHeartRate == 50)
    }

    /// The score is recomputed only until noon: without a new night, new samples from the morning change nothing.
    @Test func lateMorningSamplesDoNotChangeTheNight() {
        let heartRate = (0..<10).map { TimedSample(date: d(2026, 11, 20, 0, 0).addingTimeInterval(Double($0) * 1800), value: 50) }
        let rhr = [TimedSample(date: d(2026, 11, 20, 7, 0), value: 54)]
        let morning = aggregator.night(for: day, sdnn: [], restingHeartRate: rhr, heartRate: heartRate, sleep: typicalSleep)
        let lateHeartRate = heartRate + [TimedSample(date: d(2026, 11, 20, 11, 0), value: 44)]
        let lateRHR = rhr + [TimedSample(date: d(2026, 11, 20, 11, 30), value: 48)]
        let noon = aggregator.night(for: day, sdnn: [], restingHeartRate: lateRHR, heartRate: lateHeartRate, sleep: typicalSleep)
        #expect(morning == noon)
        #expect(noon.restingHeartRate == 50)
    }

    @Test func sdnnSampleCountCountsTheAveragedSamples() {
        #expect(aggregator.night(for: day, sdnn: typicalSDNN, restingHeartRate: [], sleep: typicalSleep).sdnnSampleCount == 3)
        #expect(aggregator.night(for: day, sdnn: [], restingHeartRate: [], sleep: typicalSleep).sdnnSampleCount == nil)
    }

    @Test func nightsBuildsOneSamplePerDay() {
        let days = [TestCalendar.day(2026, 11, 19), day]
        let nights = aggregator.nights(days: days, sdnn: typicalSDNN, restingHeartRate: [], sleep: typicalSleep)
        #expect(nights.map(\.day) == days)
        #expect(nights[0].sleep == nil)
        #expect(nights[1].sleep?.asleepMinutes == 450)
    }
}
