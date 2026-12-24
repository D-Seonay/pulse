import Foundation
import PulseDomain

/// Thins out a GPS track before keeping it: an hour of running at 1 point per second fits in a few hundred points.
public enum RouteSimplifier {
    private static let metersPerDegree = 111_320.0

    /// Douglas-Peucker in meters (local equirectangular projection). Always keeps the first and the last point.
    public static func simplify(_ points: [RunTrackPoint], toleranceMeters: Double = 5) -> [RunTrackPoint] {
        guard points.count > 2 else { return points }
        let projected = project(points)
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        // Explicit stack rather than recursion: a run of several hours carries no stack risk.
        var pending = [(first: Int, last: Int)(0, points.count - 1)]
        while let range = pending.popLast() {
            guard range.last - range.first > 1 else { continue }
            var farthest = range.first
            var farthestDistance = 0.0
            for index in (range.first + 1)..<range.last {
                let distance = distance(from: projected[index], toSegment: projected[range.first], projected[range.last])
                if distance > farthestDistance {
                    farthestDistance = distance
                    farthest = index
                }
            }
            guard farthestDistance > toleranceMeters else { continue }
            keep[farthest] = true
            pending.append((range.first, farthest))
            pending.append((farthest, range.last))
        }
        return points.indices.filter { keep[$0] }.map { points[$0] }
    }

    /// Local coordinates in meters (x toward the east, y toward the north), around the first point.
    private static func project(_ points: [RunTrackPoint]) -> [(x: Double, y: Double)] {
        let origin = points[0]
        let scale = metersPerDegree * cos(origin.latitude * .pi / 180)
        return points.map { (($0.longitude - origin.longitude) * scale, ($0.latitude - origin.latitude) * metersPerDegree) }
    }

    /// Distance from a point to a segment, in meters; a segment reduced to a point (looped track) is measured to that point.
    private static func distance(from point: (x: Double, y: Double), toSegment origin: (x: Double, y: Double),
                                 _ end: (x: Double, y: Double)) -> Double {
        let dx = end.x - origin.x
        let dy = end.y - origin.y
        let lengthSquared = dx * dx + dy * dy
        let ratio = lengthSquared == 0 ? 0 : max(0, min(1, ((point.x - origin.x) * dx + (point.y - origin.y) * dy) / lengthSquared))
        return hypot(point.x - (origin.x + ratio * dx), point.y - (origin.y + ratio * dy))
    }
}
