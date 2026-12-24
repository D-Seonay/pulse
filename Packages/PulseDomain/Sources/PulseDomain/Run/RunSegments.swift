import Foundation

/// A moment of a run: the time elapsed since the start and the cumulative distance at that moment.
public struct RunSegmentSample: Sendable, Equatable {
    /// In seconds since the start (moving time when the pauses are known).
    public var seconds: Double
    /// Cumulative distance, in meters; never decreases.
    public var meters: Double

    public init(seconds: Double, meters: Double) {
        self.seconds = seconds
        self.meters = meters
    }
}

/// The distance covered between two moments, as Apple Health records it during a run (a sample every few seconds on a
/// watch).
public struct RunDistanceSample: Sendable, Equatable {
    public var start: Date
    public var end: Date
    /// In meters.
    public var meters: Double

    public init(start: Date, end: Date, meters: Double) {
        self.start = start
        self.end = end
        self.meters = meters
    }
}

/// The best continuous segment of a run: the fastest sliding window over a given distance (5 km in a 12 km run, for example).
/// Pure computation, on a series of moments (time, cumulative distance).
public enum RunSegments {
    /// The shortest time, in seconds, to cover `distance` meters in one go; `nil` if the run is shorter.
    ///
    /// Between two moments, the distance advances at constant speed: a window edge that falls between two moments is
    /// interpolated. With a piecewise linear distance, the fastest window always has an edge on a moment: so each moment is tried
    /// as a start, then as an end, in two linear passes. The moments must be sorted by time.
    public static func fastest(meters distance: Double, in samples: [RunSegmentSample]) -> Double? {
        guard distance > 0, let first = samples.first, let last = samples.last,
              last.meters - first.meters >= distance else { return nil }
        var best = Double.infinity

        // Windows that start on a moment: the end is the first moment where the distance reaches the target.
        var end = 0
        for start in samples.indices {
            let target = samples[start].meters + distance
            guard target <= last.meters else { break }
            end = max(end, start)
            while samples[end].meters < target { end += 1 }
            let reached = time(at: target, from: samples[end - 1], to: samples[end])
            best = min(best, reached - samples[start].seconds)
        }

        // Windows that end on a moment: the start is the last moment where the distance was still the target.
        var start = 0
        for end in samples.indices {
            let target = samples[end].meters - distance
            guard target >= first.meters else { continue }
            while start + 1 < end, samples[start + 1].meters <= target { start += 1 }
            let left = time(at: target, from: samples[start], to: samples[start + 1])
            best = min(best, samples[end].seconds - left)
        }
        return best.isFinite ? best : nil
    }

    /// The moment where the distance equals `meters`, between two moments that bracket it (`lower.meters <= meters <= upper.meters`).
    private static func time(at meters: Double, from lower: RunSegmentSample, to upper: RunSegmentSample) -> Double {
        let span = upper.meters - lower.meters
        guard span > 0 else { return upper.seconds }
        return lower.seconds + (meters - lower.meters) / span * (upper.seconds - lower.seconds)
    }

    /// The moments of a recorded track: the time since the first point and the cumulative distance (haversine) point to point.
    /// Replay must never make a segment faster than reality:
    /// - a step faster than `maxSpeed` (m/s) does not count in distance: it is a jump over a pause (by bus, by car) or an outlier;
    /// - `totalMeters`, if known and shorter than the track, shortens the distance to that of the session (the distance covered
    ///   during a pause is not in it); a track shorter than the session is never lengthened.
    public static func samples(from points: [RunTrackPoint], totalMeters: Double? = nil,
                               maxSpeed: Double = .infinity) -> [RunSegmentSample] {
        guard let origin = points.first?.timestamp else { return [] }
        var cumulative = 0.0
        var raw: [RunSegmentSample] = []
        raw.reserveCapacity(points.count)
        for (index, point) in points.enumerated() {
            if index > 0 {
                let step = meters(from: points[index - 1], to: point)
                let elapsed = point.timestamp.timeIntervalSince(points[index - 1].timestamp)
                if elapsed > 0, step / elapsed <= maxSpeed { cumulative += step }
            }
            raw.append(RunSegmentSample(seconds: point.timestamp.timeIntervalSince(origin), meters: cumulative))
        }
        guard let total = totalMeters, total > 0, cumulative > total else { return raw }
        let scale = total / cumulative
        var scaled = raw.map { RunSegmentSample(seconds: $0.seconds, meters: $0.meters * scale) }
        // When shortened, the last moment equals exactly the session distance: rounding does not exceed it.
        scaled[scaled.count - 1].meters = total
        return scaled
    }

    private static let earthRadius = 6_371_000.0

    /// The moments of a run read from Apple Health, from its distance samples: the time since the start of the first sample and
    /// the cumulative distance. As for a track, replay never makes a segment faster than reality:
    /// - between two samples (a pause), the distance does not move but time passes;
    /// - a sample that overlaps the previous one (duplicate from another source) is dropped, like a sample faster than
    ///   `maxSpeed` (m/s), with no duration or no positive distance.
    public static func samples(from distances: [RunDistanceSample], maxSpeed: Double = .infinity) -> [RunSegmentSample] {
        let sorted = distances.sorted { $0.start != $1.start ? $0.start < $1.start : $0.end < $1.end }
        var origin: Date?
        var lastEnd: Date?
        var cumulative = 0.0
        var result: [RunSegmentSample] = []
        result.reserveCapacity(sorted.count * 2)
        for sample in sorted {
            let elapsed = sample.end.timeIntervalSince(sample.start)
            guard elapsed > 0, sample.meters > 0, sample.meters / elapsed <= maxSpeed else { continue }
            if let lastEnd, sample.start < lastEnd { continue }
            let first = origin ?? sample.start
            origin = first
            // The start of the sample opens a new moment, unless it follows the previous one with no gap.
            if sample.start != lastEnd {
                result.append(RunSegmentSample(seconds: sample.start.timeIntervalSince(first), meters: cumulative))
            }
            cumulative += sample.meters
            result.append(RunSegmentSample(seconds: sample.end.timeIntervalSince(first), meters: cumulative))
            lastEnd = sample.end
        }
        return result
    }

    /// Haversine distance between two points, in meters.
    static func meters(from origin: RunTrackPoint, to target: RunTrackPoint) -> Double {
        let latA = origin.latitude * .pi / 180
        let latB = target.latitude * .pi / 180
        let deltaLat = latB - latA
        let deltaLon = (target.longitude - origin.longitude) * .pi / 180
        let haversine = sin(deltaLat / 2) * sin(deltaLat / 2) + cos(latA) * cos(latB) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(haversine)))
    }
}
