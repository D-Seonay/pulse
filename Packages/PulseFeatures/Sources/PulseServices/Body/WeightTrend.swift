import Foundation
import PulseDomain

/// The weight of a day: the retained measurement (spec M7 §14).
public struct WeightDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var weightKg: Double
    public var source: MeasurementSource

    public var id: Date { date }

    public init(date: Date, weightKg: Double, source: MeasurementSource) {
        self.date = date
        self.weightKg = weightKg
        self.source = source
    }
}

/// The last body fat read.
public struct BodyFatReading: Sendable, Equatable {
    public var percent: Double
    public var date: Date

    public init(percent: Double, date: Date) {
        self.percent = percent
        self.date = date
    }
}

/// The weight trend: one value per measured day, then the average of the measured days of the last 7 days. Pure: the days
/// are calendar days (`startOfDay`, `date(byAdding: .day)`), never seconds.
public struct WeightTrend: Sendable, Equatable {
    /// The days of the average.
    public static let window = 7
    /// With no weigh-in for this many days, the trend is shown with its date.
    public static let staleDays = 14
    /// The oldest reference day of `change30Days`, in days before `lastMeasured`.
    public static let changeReferenceMaxDays = 37

    /// One value per measured day, chronological.
    public var days: [WeightDay]
    /// For each measured day, the average of the measured days of the 7 days ending that day (the date is the start of the day).
    public var trendPoints: [StatsPoint]
    /// The last trend point.
    public var current: Double?
    /// The start of the last measured day.
    public var lastMeasured: Date?
    /// No weigh-in for 14 days.
    public var isStale: Bool
    /// `current` minus the trend of the last measured day between 37 and 30 days before `lastMeasured`; nil without such a day,
    /// so that « en 30 j » never compares with a weigh-in several months old.
    public var change30Days: Double?
    public var latestBodyFat: BodyFatReading?

    public static func make(measurements: [BodyMeasurement], now: Date, calendar: Calendar) -> WeightTrend {
        let days = weightDays(of: measurements, calendar: calendar)
        let points = days.map { day in
            let first = calendar.date(byAdding: .day, value: 1 - window, to: day.date) ?? day.date
            let inWindow = days.filter { $0.date >= first && $0.date <= day.date }
            return StatsPoint(date: day.date, value: inWindow.map(\.weightKg).reduce(0, +) / Double(inWindow.count))
        }
        let lastMeasured = days.last?.date
        let today = calendar.startOfDay(for: now)
        let staleLimit = calendar.date(byAdding: .day, value: -staleDays, to: today) ?? today
        let fat = measurements.filter { $0.bodyFatPercent != nil }.max { lhs, rhs in
            lhs.date != rhs.date ? lhs.date < rhs.date : lhs.createdAt < rhs.createdAt
        }
        return WeightTrend(
            days: days, trendPoints: points, current: points.last?.value, lastMeasured: lastMeasured,
            isStale: lastMeasured.map { $0 < staleLimit } ?? false,
            change30Days: change(points: points, lastMeasured: lastMeasured, calendar: calendar),
            latestBodyFat: fat.flatMap { measurement in
                measurement.bodyFatPercent.map { BodyFatReading(percent: $0, date: measurement.date) }
            })
    }

    /// One value per day: the day's last weight measurement by `date`, a manual measurement winning over Apple Health.
    private static func weightDays(of measurements: [BodyMeasurement], calendar: Calendar) -> [WeightDay] {
        let weighed = measurements.filter { $0.weightKg != nil }
        let byDay = Dictionary(grouping: weighed) { calendar.startOfDay(for: $0.date) }
        return byDay.keys.sorted().compactMap { day in
            let candidates = byDay[day] ?? []
            let manual = candidates.filter { $0.source == .manual }
            let pool = manual.isEmpty ? candidates : manual
            let chosen = pool.max { lhs, rhs in
                lhs.date != rhs.date ? lhs.date < rhs.date : lhs.createdAt < rhs.createdAt
            }
            return chosen?.weightKg.map { WeightDay(date: day, weightKg: $0, source: chosen?.source ?? .manual) }
        }
    }

    private static func change(points: [StatsPoint], lastMeasured: Date?, calendar: Calendar) -> Double? {
        guard let last = points.last, let lastMeasured,
              let limit = calendar.date(byAdding: .day, value: -30, to: lastMeasured),
              let oldest = calendar.date(byAdding: .day, value: -changeReferenceMaxDays, to: lastMeasured),
              let reference = points.last(where: { $0.date <= limit }), reference.date >= oldest else { return nil }
        return last.value - reference.value
    }
}

/// Keeps `UserProfile.weightKg` on the weight entered in Pulse (spec M7 §14, M8 §5.3): the profile is synced by iCloud,
/// Apple Health weigh-ins are not (M8a), so no Apple Health value enters it.
public enum ProfileWeightSync {
    /// The days of a trend: 7 days of average, 30 days of reading.
    private static let lookbackDays = 30

    /// Sets `UserProfile.weightKg` to the trend (rounded to the tenth) of the **manual** weigh-ins of the last 30 days, or else
    /// to the weight of the last manual weigh-in if there is no trend. With no manual weigh-in, the weight is cleared if Apple
    /// Health weigh-ins exist (it must no longer carry a value from Apple Health), and left as is otherwise. Only writes if the
    /// value changes; nothing without a profile.
    public static func apply(measurements: any BodyMeasurementRepository, profiles: any ProfileRepository, now: Date,
                             calendar: Calendar) async throws {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -lookbackDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let all = try await measurements.measurements(from: .distantPast, to: end)
        let manual = all.filter { $0.source == .manual && $0.weightKg != nil }
        let target: Double?
        if !manual.isEmpty {
            let recent = manual.filter { $0.date >= start }
            let latest = manual.max { lhs, rhs in lhs.date != rhs.date ? lhs.date < rhs.date : lhs.createdAt < rhs.createdAt }
            guard let weight = WeightTrend.make(measurements: recent, now: now, calendar: calendar).current ?? latest?.weightKg
            else { return }
            target = (weight * 10).rounded() / 10
        } else if all.contains(where: { $0.source == .appleHealth && $0.weightKg != nil }) {
            target = nil
        } else {
            return
        }
        try await profiles.update { profile in
            guard profile.weightKg != target else { return }
            profile.weightKg = target
            profile.updatedAt = now
        }
    }

    /// The weight used by calculations (read on the device, Apple Health included): the trend of all weigh-ins of the last 30
    /// days, otherwise the last weigh-in, whatever its source and date (the manual weigh-in wins on the same day), otherwise the
    /// profile weight. The last 30 days are read alone; the full history only without a recent trend.
    public static func currentWeight(measurements: any BodyMeasurementRepository, profiles: any ProfileRepository, now: Date,
                                     calendar: Calendar) async -> Double? {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -lookbackDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        if let recent = try? await measurements.measurements(from: start, to: end),
           let current = WeightTrend.make(measurements: recent, now: now, calendar: calendar).current {
            return current
        }
        if let all = try? await measurements.measurements(from: .distantPast, to: end),
           let latest = WeightTrend.make(measurements: all, now: now, calendar: calendar).days.last {
            return latest.weightKg
        }
        return (try? await profiles.load())?.weightKg
    }
}
