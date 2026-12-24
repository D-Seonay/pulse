import Foundation
import PulseDomain

/// The body photos of one day they were taken: at most one per pose.
public struct BodyPhotoDay: Sendable, Equatable, Identifiable {
    /// The start of the local day.
    public var day: Date
    public var photos: [BodyPose: BodyPhoto]

    public var id: Date { day }

    public init(day: Date, photos: [BodyPose: BodyPhoto]) {
        self.day = day
        self.photos = photos
    }
}

/// The trend weight, in kilograms, on the dates of two body photos.
public struct BodyWeightSpan: Sendable, Equatable {
    public var before: Double
    public var after: Double

    public init(before: Double, after: Double) {
        self.before = before
        self.after = after
    }

    /// After minus before.
    public var change: Double { after - before }
}

/// The body photo timeline: capture days, comparable poses, default pair and weight change. Pure: days are calendar days
/// (`startOfDay`), never seconds.
public enum BodyPhotoTimeline {
    /// One day per capture date, most recent first; if two photos have the same pose and day, the most recent wins.
    public static func days(_ photos: [BodyPhoto], calendar: Calendar) -> [BodyPhotoDay] {
        let byDay = Dictionary(grouping: photos) { calendar.startOfDay(for: $0.takenAt) }
        return byDay.keys.sorted(by: >).map { day in
            let kept = Dictionary(grouping: byDay[day] ?? [], by: \.pose).compactMapValues { newest(of: $0) }
            return BodyPhotoDay(day: day, photos: kept)
        }
    }

    /// The photo of this pose taken that day, the most recent if there are several.
    public static func existing(pose: BodyPose, on date: Date, in photos: [BodyPhoto], calendar: Calendar) -> BodyPhoto? {
        newest(of: photos.filter { $0.pose == pose && calendar.isDate($0.takenAt, inSameDayAs: date) })
    }

    /// The poses that have at least two different days, in the order of `BodyPose.allCases`.
    public static func comparablePoses(_ photos: [BodyPhoto], calendar: Calendar) -> [BodyPose] {
        BodyPose.allCases.filter { pose in
            Set(photos.filter { $0.pose == pose }.map { calendar.startOfDay(for: $0.takenAt) }).count >= 2
        }
    }

    /// The oldest and the most recent photo of the pose; nil under two days.
    public static func defaultPair(pose: BodyPose, in photos: [BodyPhoto],
                                   calendar: Calendar) -> (before: BodyPhoto, after: BodyPhoto)? {
        let ofPose = days(photos.filter { $0.pose == pose }, calendar: calendar).compactMap { $0.photos[pose] }
        guard ofPose.count >= 2, let after = ofPose.first, let before = ofPose.last else { return nil }
        return (before, after)
    }

    /// Trend after minus trend before. A date's trend is the one of the last measured day in the 7 days ending that day
    /// (`WeightTrend.window`); nil if either is missing.
    public static func weightChange(trend: WeightTrend, from: Date, to: Date, calendar: Calendar) -> Double? {
        weightSpan(trend: trend, from: from, to: to, calendar: calendar)?.change
    }

    /// The trend weight on both dates; nil if either is missing.
    public static func weightSpan(trend: WeightTrend, from: Date, to: Date, calendar: Calendar) -> BodyWeightSpan? {
        guard let before = trendValue(of: trend, on: from, calendar: calendar),
              let after = trendValue(of: trend, on: to, calendar: calendar) else { return nil }
        return BodyWeightSpan(before: before, after: after)
    }

    private static func trendValue(of trend: WeightTrend, on date: Date, calendar: Calendar) -> Double? {
        let end = calendar.startOfDay(for: date)
        guard let start = calendar.date(byAdding: .day, value: 1 - WeightTrend.window, to: end) else { return nil }
        return trend.trendPoints.last { $0.date >= start && $0.date <= end }?.value
    }

    /// The photo added last; on a tie, the latest capture date.
    private static func newest(of photos: [BodyPhoto]) -> BodyPhoto? {
        photos.max { lhs, rhs in
            lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.takenAt < rhs.takenAt
        }
    }
}
