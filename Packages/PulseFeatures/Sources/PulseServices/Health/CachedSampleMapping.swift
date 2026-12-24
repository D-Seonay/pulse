import Foundation
import PulseDomain

/// Conversion of the local cache records into the samples that the night aggregation consumes.
enum CachedSampleMapping {
    static func timedSamples(_ cached: [CachedHealthSample]) -> [TimedSample] {
        cached.compactMap { sample in sample.value.map { TimedSample(date: sample.start, value: $0) } }
    }

    static func sleepIntervals(_ cached: [CachedHealthSample]) -> [SleepInterval] {
        cached.compactMap { sample in sample.sleepStage.map { SleepInterval(start: sample.start, end: sample.end, stage: $0) } }
    }
}
