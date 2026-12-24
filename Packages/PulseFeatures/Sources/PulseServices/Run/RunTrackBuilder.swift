import Foundation
import PulseDomain

/// Builds a run point by point: filtered GPS distance, km crossings, paces and elevation gain.
/// Pure computation, without clock or sensor: the run service passes it the points and the pauses.
public struct RunTrackBuilder: Sendable, Equatable {
    /// Beyond this, the point is ignored (m).
    public static let maxHorizontalAccuracy = 25.0
    /// Beyond this, the point is ignored: 25 km/h (m/s).
    public static let maxSpeed = 25.0 / 3.6
    /// Accuracy from which GPS is « Prêt » (m).
    public static let readyAccuracy = 20.0

    /// Below this step from the last retained point, the point is noise while stopped: it is ignored (m).
    public static let minimumStep = 5.0

    private static let earthRadius = 6_371_000.0
    private static let kilometer = 1_000.0
    private static let shortKilometer = 100.0
    /// Below this remainder after the last km, no partial km is added (except in the first km): it would be GPS noise.
    private static let minPartialMeters = 10.0
    private static let paceWindow = 30.0
    private static let minWindowMeters = 20.0
    private static let minAveragePaceMeters = 50.0
    private static let maxVerticalAccuracy = 10.0
    private static let elevationHysteresis = 3.0

    public let startedAt: Date
    public private(set) var distanceMeters = 0.0
    /// Retained points, for Health and simplification.
    public private(set) var accepted: [RunTrackPoint] = []
    public private(set) var lastMovementAt: Date?
    /// Cumulative distance at each retained point, same index as `accepted`.
    private var cumulative: [Double] = []
    /// Interpolated time of the crossing of each multiple of 1,000 m.
    private var crossings: [Date] = []
    private var startsSegment = true

    public init(startedAt: Date) {
        self.startedAt = startedAt
    }

    /// Adds a point. Returns the number of the km passed, if any. A point from before the start (cached position) is ignored.
    @discardableResult
    public mutating func add(_ point: RunTrackPoint, isPaused: Bool) -> Int? {
        guard !isPaused, point.timestamp >= startedAt, point.horizontalAccuracy >= 0,
              point.horizontalAccuracy <= Self.maxHorizontalAccuracy else { return nil }
        guard let last = accepted.last else {
            retain(point, distance: 0)
            return nil
        }
        if startsSegment {
            retain(point, distance: 0)
            return nil
        }
        let step = Self.meters(from: last, to: point)
        let elapsed = point.timestamp.timeIntervalSince(last.timestamp)
        // Implied speed against the last retained point: a single outlier does not discard the following ones.
        guard elapsed > 0, step / elapsed <= Self.maxSpeed else { return nil }
        // Noise while stopped does not become the reference point: the next one is always measured against the last retained point.
        guard step >= Self.minimumStep else { return nil }
        let before = distanceMeters
        retain(point, distance: step)
        lastMovementAt = point.timestamp
        return recordCrossings(from: last.timestamp, elapsed: elapsed, before: before, step: step)
    }

    /// After a pause or a resume: the next point opens a new segment, with no distance from the previous one.
    public mutating func breakSegment() {
        startsSegment = true
    }

    /// A run replayed from its raw points and its pauses, as if it had been built live.
    public static func replay(startedAt: Date, points: [RunTrackPoint], pauses: [RunPause]) -> RunTrackBuilder {
        var builder = RunTrackBuilder(startedAt: startedAt)
        var wasPaused = false
        for point in points {
            let paused = pauses.contains { point.timestamp >= $0.start && point.timestamp < ($0.end ?? .distantFuture) }
            if paused != wasPaused {
                builder.breakSegment()
                wasPaused = paused
            }
            builder.add(point, isPaused: paused)
        }
        return builder
    }

    // MARK: Time per km

    /// One time per km passed, pauses removed; the last partial km goes up to `end`.
    /// A remainder under 10 m after the last km is not a partial km (GPS noise), except in the first km,
    /// where the run in progress always returns a single partial time.
    public func splits(pauses: [RunPause], end: Date) -> [RunSplit] {
        var splits: [RunSplit] = []
        var previous = 0.0
        for (index, crossing) in crossings.enumerated() {
            let moving = RunClock.movingSeconds(from: startedAt, pauses: pauses, at: crossing)
            splits.append(RunSplit(kilometer: index + 1, seconds: moving - previous, distanceMeters: Self.kilometer))
            previous = moving
        }
        let partial = distanceMeters - Double(crossings.count) * Self.kilometer
        if partial >= Self.minPartialMeters || (crossings.isEmpty && partial > 0) {
            let moving = RunClock.movingSeconds(from: startedAt, pauses: pauses, at: end)
            splits.append(RunSplit(kilometer: crossings.count + 1, seconds: max(0, moving - previous), distanceMeters: partial))
        }
        return splits
    }

    // MARK: Best segments

    /// The moving time and the cumulative distance at each retained point, to look for best segments: pauses count neither in
    /// time nor in distance.
    /// `from`: the index of the first point to convert, to convert only the points that arrived since.
    public func segmentSamples(pauses: [RunPause], from first: Int = 0) -> [RunSegmentSample] {
        guard first < accepted.count else { return [] }
        return zip(accepted[first...], cumulative[first...]).map { point, meters in
            RunSegmentSample(seconds: RunClock.movingSeconds(from: startedAt, pauses: pauses, at: point.timestamp), meters: meters)
        }
    }

    // MARK: Paces

    /// Pace of the current km (s/km). Under 100 m into the km, that of the last 30 seconds of movement.
    public func currentKilometerPace(pauses: [RunPause], at date: Date) -> Int? {
        let moving = RunClock.movingSeconds(from: startedAt, pauses: pauses, at: date)
        let lastCrossing = crossings.last.map { RunClock.movingSeconds(from: startedAt, pauses: pauses, at: $0) } ?? 0
        let meters = distanceMeters - Double(crossings.count) * Self.kilometer
        if meters >= Self.shortKilometer { return Self.pace(seconds: moving - lastCrossing, meters: meters) }
        guard moving >= Self.paceWindow else { return nil }
        let windowMeters = distanceMeters - distance(atMovingSeconds: moving - Self.paceWindow, pauses: pauses)
        guard windowMeters >= Self.minWindowMeters else { return nil }
        return Self.pace(seconds: Self.paceWindow, meters: windowMeters)
    }

    /// Average pace since the start (s/km); `nil` under 50 m.
    public func averagePace(pauses: [RunPause], at date: Date) -> Int? {
        guard distanceMeters >= Self.minAveragePaceMeters else { return nil }
        return Self.pace(seconds: RunClock.movingSeconds(from: startedAt, pauses: pauses, at: date), meters: distanceMeters)
    }

    // MARK: Elevation gain

    /// Positive elevation gain (m), with 3 m hysteresis on points with reliable altitude (≤ 10 m); `nil` if fewer than half are.
    public func elevationGainMeters() -> Double? {
        let altitudes = accepted.compactMap { point -> Double? in
            guard let altitude = point.altitude, let accuracy = point.verticalAccuracy,
                  accuracy >= 0, accuracy <= Self.maxVerticalAccuracy else { return nil }
            return altitude
        }
        guard !accepted.isEmpty, altitudes.count * 2 >= accepted.count, let first = altitudes.first else { return nil }
        var gain = 0.0
        var climbing = false
        var low = first
        var high = first
        for altitude in altitudes.dropFirst() {
            if climbing {
                if altitude > high {
                    gain += altitude - high
                    high = altitude
                } else if high - altitude >= Self.elevationHysteresis {
                    climbing = false
                    low = altitude
                }
            } else {
                low = min(low, altitude)
                if altitude - low >= Self.elevationHysteresis {
                    climbing = true
                    gain += altitude - low
                    high = altitude
                }
            }
        }
        return gain
    }

    // MARK: Internals

    private mutating func retain(_ point: RunTrackPoint, distance step: Double) {
        startsSegment = false
        distanceMeters += step
        accepted.append(point)
        cumulative.append(distanceMeters)
    }

    /// Records the km crossings between the previous point and the one just retained; returns the last number passed.
    private mutating func recordCrossings(from previousTime: Date, elapsed: TimeInterval, before: Double, step: Double) -> Int? {
        var crossed: Int?
        var next = crossings.count + 1
        while Double(next) * Self.kilometer <= distanceMeters {
            let fraction = (Double(next) * Self.kilometer - before) / step
            crossings.append(previousTime.addingTimeInterval(fraction * elapsed))
            crossed = next
            next += 1
        }
        return crossed
    }

    /// Cumulative distance at moving time `seconds`, interpolated between two retained points.
    private func distance(atMovingSeconds seconds: Double, pauses: [RunPause]) -> Double {
        var upper = accepted.count - 1
        while upper > 0 {
            let lowerMoving = RunClock.movingSeconds(from: startedAt, pauses: pauses, at: accepted[upper - 1].timestamp)
            if lowerMoving <= seconds { break }
            upper -= 1
        }
        guard upper > 0 else { return 0 }
        let lowerMoving = RunClock.movingSeconds(from: startedAt, pauses: pauses, at: accepted[upper - 1].timestamp)
        let upperMoving = RunClock.movingSeconds(from: startedAt, pauses: pauses, at: accepted[upper].timestamp)
        guard upperMoving > lowerMoving else { return cumulative[upper] }
        let fraction = min(1, max(0, (seconds - lowerMoving) / (upperMoving - lowerMoving)))
        return cumulative[upper - 1] + fraction * (cumulative[upper] - cumulative[upper - 1])
    }

    private static func pace(seconds: Double, meters: Double) -> Int? {
        guard meters > 0, seconds > 0 else { return nil }
        return Int((seconds / meters * kilometer).rounded())
    }

    /// Haversine distance between two points, in meters.
    private static func meters(from origin: RunTrackPoint, to target: RunTrackPoint) -> Double {
        let latA = origin.latitude * .pi / 180
        let latB = target.latitude * .pi / 180
        let deltaLat = latB - latA
        let deltaLon = (target.longitude - origin.longitude) * .pi / 180
        let haversine = sin(deltaLat / 2) * sin(deltaLat / 2) + cos(latA) * cos(latB) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(haversine)))
    }
}
