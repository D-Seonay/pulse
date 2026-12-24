import Foundation
@testable import PulseDomain
import Testing

@Suite("Best segment of a run")
struct RunSegmentsTests {
    /// A run at a given pace per kilometer, one instant per kilometer: `paces[i]` is the time of the (i+1)th km.
    private static func kilometres(_ paces: [Double]) -> [RunSegmentSample] {
        var samples = [RunSegmentSample(seconds: 0, meters: 0)]
        for pace in paces {
            let last = samples[samples.count - 1]
            samples.append(RunSegmentSample(seconds: last.seconds + pace, meters: last.meters + 1_000))
        }
        return samples
    }

    @Test("a fast 5 km in the middle of a 12 km outing is found, not the average pace")
    func fastFiveKInsideALongerRun() throws {
        // 3 km at 6:00, 5 km at 4:30, 4 km at 6:00.
        let samples = Self.kilometres(Array(repeating: 360, count: 3) + Array(repeating: 270, count: 5)
            + Array(repeating: 360, count: 4))
        let best = try #require(RunSegments.fastest(meters: 5_000, in: samples))
        #expect(best == 1_350)
        let average = samples[samples.count - 1].seconds * 5_000 / 12_000
        #expect(best < average)
    }

    @Test("the window edge falls between two instants: it is interpolated")
    func windowEdgeIsInterpolated() throws {
        // 0 → 1 000 m in 300 s, then 1 000 → 3 000 m in 400 s (faster pace): the best 1.5 km is in the fast part, both its edges between
        // two instants.
        let samples = [RunSegmentSample(seconds: 0, meters: 0), RunSegmentSample(seconds: 300, meters: 1_000),
                       RunSegmentSample(seconds: 700, meters: 3_000)]
        #expect(RunSegments.fastest(meters: 1_500, in: samples) == 300)
        // 2 500 m: the window must spill into the slow part, from 500 m to 3 000 m.
        #expect(RunSegments.fastest(meters: 2_500, in: samples) == 550)
    }

    @Test("a distance covered exactly returns the total time; a longer one returns nothing")
    func exactAndTooLongDistances() {
        let samples = Self.kilometres([300, 310, 320, 330, 340])
        #expect(RunSegments.fastest(meters: 5_000, in: samples) == 1_600)
        #expect(RunSegments.fastest(meters: 5_001, in: samples) == nil)
        #expect(RunSegments.fastest(meters: 1_000, in: samples) == 300)
        #expect(RunSegments.fastest(meters: 1_000, in: []) == nil)
        #expect(RunSegments.fastest(meters: 0, in: samples) == nil)
    }

    @Test("a stop (stationary distance) is counted only if it is inside the window")
    func stopsOnlyCountInsideTheWindow() throws {
        // 2 km in 600 s, 120 s stop, 2 km in 500 s.
        let samples = [RunSegmentSample(seconds: 0, meters: 0), RunSegmentSample(seconds: 600, meters: 2_000),
                       RunSegmentSample(seconds: 720, meters: 2_000), RunSegmentSample(seconds: 1_220, meters: 4_000)]
        // The best 2 km is the second half, which starts at the end of the stop.
        #expect(RunSegments.fastest(meters: 2_000, in: samples) == 500)
        // 3 km must cross the stop: 1 km of the first half (300 s) + the stop + 2 km (500 s).
        #expect(RunSegments.fastest(meters: 3_000, in: samples) == 920)
    }

    @Test("on an irregular series, the sliding window equals the exhaustive search")
    func matchesABruteForceSearch() throws {
        var generator = SeededGenerator(seed: 42)
        var samples = [RunSegmentSample(seconds: 0, meters: 0)]
        for _ in 0..<400 {
            let last = samples[samples.count - 1]
            let step = Double.random(in: 0...30, using: &generator)
            let time = Double.random(in: 3...12, using: &generator)
            samples.append(RunSegmentSample(seconds: last.seconds + time, meters: last.meters + step))
        }
        for distance in [500.0, 1_234.5, 3_000] {
            let fast = try #require(RunSegments.fastest(meters: distance, in: samples))
            let brute = try #require(Self.bruteForce(meters: distance, in: samples))
            #expect(abs(fast - brute) < 1e-6)
        }
    }

    @Test("the instants of a track follow the time of the first point and are rescaled to the session distance")
    func samplesFromTrackPoints() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        // Three points heading north, about 111 m between two (0.001° of latitude).
        let points = (0..<3).map {
            RunTrackPoint(timestamp: start.addingTimeInterval(Double($0) * 30), latitude: 48.0 + Double($0) * 0.001,
                          longitude: 2.0, horizontalAccuracy: 5)
        }
        let raw = RunSegments.samples(from: points)
        #expect(raw.map(\.seconds) == [0, 30, 60])
        #expect(abs(raw[2].meters - 222.4) < 0.5)

        // A session shorter than the track shortens it, the last instant exactly on its distance.
        let shortened = RunSegments.samples(from: points, totalMeters: 200)
        #expect(shortened[2].meters == 200)
        #expect(abs(shortened[1].meters - 100) < 0.1)
        #expect(RunSegments.samples(from: []).isEmpty)
    }

    @Test("a session longer than the track never extends it: a reloaded segment is no faster than reality")
    func longerSessionNeverStretchesTheTrack() {
        let start = Date(timeIntervalSince1970: 1_000)
        let points = (0..<3).map {
            RunTrackPoint(timestamp: start.addingTimeInterval(Double($0) * 30), latitude: 48.0 + Double($0) * 0.001,
                          longitude: 2.0, horizontalAccuracy: 5)
        }
        #expect(RunSegments.samples(from: points, totalMeters: 250) == RunSegments.samples(from: points))
    }

    @Test("a jump too fast for a run (on a bus during a pause) does not count toward distance")
    func jumpsFasterThanRunningAreIgnored() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        // 2 km in 600 s, then 3 km in 300 s (36 km/h, on a bus during a pause), then 2 km in 600 s.
        let degree = 1_000 / 111_195.0
        let marks: [(seconds: Double, kilometres: Double)] = [(0, 0), (600, 2), (900, 5), (1_500, 7)]
        let points = marks.map {
            RunTrackPoint(timestamp: start.addingTimeInterval($0.seconds), latitude: 48.0 + $0.kilometres * degree, longitude: 2.0,
                          horizontalAccuracy: 5)
        }
        let samples = RunSegments.samples(from: points, maxSpeed: 25 / 3.6)
        #expect(abs(samples[3].meters - 4_000) < 5)
        #expect(abs(samples[2].meters - samples[1].meters) < 0.001)
        // Without the filter, the jump would make a 5 km in 900 s; with it, there is not even 5 km.
        #expect(RunSegments.fastest(meters: 5_000, in: RunSegments.samples(from: points)) != nil)
        #expect(RunSegments.fastest(meters: 5_000, in: samples) == nil)
    }

    /// An Apple Health run, one distance sample every 10 s: `speeds[i]` is the speed (m/s) of the (i+1)th km.
    private static func healthDistances(_ speeds: [Double], start: Date) -> [RunDistanceSample] {
        var samples: [RunDistanceSample] = []
        var time = start
        for speed in speeds {
            for _ in 0..<Int(1_000 / (speed * 10)) {
                samples.append(RunDistanceSample(start: time, end: time.addingTimeInterval(10), meters: speed * 10))
                time = time.addingTimeInterval(10)
            }
        }
        return samples
    }

    @Test("the Apple Health distance samples give the fast 5 km in the middle of a 12 km outing")
    func fastFiveKFromHealthDistances() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        // 3 km at 2.5 m/s (6:40/km), 5 km at 4 m/s (4:10/km), 4 km at 2.5 m/s.
        let distances = Self.healthDistances(Array(repeating: 2.5, count: 3) + Array(repeating: 4, count: 5)
            + Array(repeating: 2.5, count: 4), start: start)
        let samples = RunSegments.samples(from: distances.shuffled())
        #expect(samples.first == RunSegmentSample(seconds: 0, meters: 0))
        #expect(abs((samples.last?.meters ?? 0) - 12_000) < 1e-6)
        // Consecutive samples do not double the instants.
        #expect(samples.count == distances.count + 1)
        let best = try #require(RunSegments.fastest(meters: 5_000, in: samples))
        #expect(abs(best - 1_250) < 1e-3)
        #expect(best < samples[samples.count - 1].seconds * 5_000 / 12_000)
    }

    @Test("a pause between two samples counts in time, not in distance")
    func healthPauseCountsAsTime() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        // 2 km in 600 s, 120 s pause with no sample, 2 km in 500 s.
        let distances = [RunDistanceSample(start: start, end: start.addingTimeInterval(600), meters: 2_000),
                         RunDistanceSample(start: start.addingTimeInterval(720), end: start.addingTimeInterval(1_220),
                                           meters: 2_000)]
        let samples = RunSegments.samples(from: distances)
        #expect(samples == [RunSegmentSample(seconds: 0, meters: 0), RunSegmentSample(seconds: 600, meters: 2_000),
                            RunSegmentSample(seconds: 720, meters: 2_000), RunSegmentSample(seconds: 1_220, meters: 4_000)])
        #expect(RunSegments.fastest(meters: 3_000, in: samples) == 920)
    }

    @Test("a sample that overlaps, is too fast, or has no duration or no distance is discarded")
    func healthOutliersAreIgnored() {
        let start = Date(timeIntervalSince1970: 1_000)
        let at = { (seconds: Double) in start.addingTimeInterval(seconds) }
        let distances = [RunDistanceSample(start: at(0), end: at(100), meters: 300),
                         // Duplicate from another source, straddling the first.
                         RunDistanceSample(start: at(50), end: at(150), meters: 300),
                         RunDistanceSample(start: at(100), end: at(200), meters: 300),
                         // 30 m/s: a jump, not a run.
                         RunDistanceSample(start: at(200), end: at(210), meters: 300),
                         RunDistanceSample(start: at(210), end: at(210), meters: 5),
                         RunDistanceSample(start: at(210), end: at(220), meters: 0)]
        let samples = RunSegments.samples(from: distances, maxSpeed: 25 / 3.6)
        #expect(samples == [RunSegmentSample(seconds: 0, meters: 0), RunSegmentSample(seconds: 100, meters: 300),
                            RunSegmentSample(seconds: 200, meters: 600)])
        #expect(RunSegments.samples(from: []).isEmpty)
    }

    /// Every instant as start and as end, with interpolation: the slow reference.
    private static func bruteForce(meters distance: Double, in samples: [RunSegmentSample]) -> Double? {
        func time(at meters: Double, latest: Bool) -> Double? {
            let indices = latest ? Array(samples.indices.reversed()) : Array(samples.indices)
            for index in indices {
                let sample = samples[index]
                if latest, sample.meters <= meters {
                    guard index + 1 < samples.count else { return sample.seconds }
                    let next = samples[index + 1]
                    return sample.seconds + (meters - sample.meters) / (next.meters - sample.meters) * (next.seconds - sample.seconds)
                }
                if !latest, sample.meters >= meters {
                    guard index > 0 else { return sample.seconds }
                    let previous = samples[index - 1]
                    return previous.seconds + (meters - previous.meters) / (sample.meters - previous.meters)
                        * (sample.seconds - previous.seconds)
                }
            }
            return nil
        }
        var best: Double?
        for sample in samples {
            if let end = time(at: sample.meters + distance, latest: false) {
                best = min(best ?? .infinity, end - sample.seconds)
            }
            if sample.meters - distance >= 0, let start = time(at: sample.meters - distance, latest: true) {
                best = min(best ?? .infinity, sample.seconds - start)
            }
        }
        return best
    }
}

/// A reproducible generator (SplitMix64): the random fixture is the same on every run.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
