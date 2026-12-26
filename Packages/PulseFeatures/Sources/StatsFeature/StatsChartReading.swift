import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The reading of a chart under the finger: where to draw the rule, the date and the values written in the annotation, and the same
/// reading spoken by VoiceOver.
struct StatsChartReading: Equatable {
    /// The position of the rule on the date axis: the date of the point, or the middle of its bucket when the mark covers a day
    /// or a week (Swift Charts puts the points and the center of the bars there).
    let date: Date
    /// « 12 nov. », « Nuit du 12 nov. », « Semaine du 9 nov. ».
    let title: String
    /// One value per line, with its unit: « 56 ms », « Ligne de base 54 ms ».
    let lines: [String]
    /// « Nuit du 12 novembre, 56 millisecondes, ligne de base 54 millisecondes ».
    let spoken: String
}

/// The readings of the Stats charts with a date axis: the point nearest the finger, then its texts, in the formats of
/// `StatsText`. Pure functions, tested.
enum StatsChartReadings {
    /// The item whose mark is nearest to `date`: its bucket middle when `unit` is given, its date otherwise. `nil`
    /// without items.
    static func nearest<Item>(_ items: [Item], to date: Date, unit: Calendar.Component?, calendar: Calendar,
                              at itemDate: (Item) -> Date) -> Item? {
        items.min { lhs, rhs in
            let left = abs(anchor(itemDate(lhs), unit: unit, calendar: calendar).timeIntervalSince(date))
            let right = abs(anchor(itemDate(rhs), unit: unit, calendar: calendar).timeIntervalSince(date))
            return left < right
        }
    }

    /// The middle of the bucket that starts at `start`, or `start` itself without a bucket.
    static func anchor(_ start: Date, unit: Calendar.Component?, calendar: Calendar) -> Date {
        guard let unit, let end = calendar.date(byAdding: unit, value: 1, to: start) else { return start }
        return start.addingTimeInterval(end.timeIntervalSince(start) / 2)
    }

    /// The bucket unit of a chart: a day or a week.
    static func unit(of bucket: StatsBucket) -> Calendar.Component {
        bucket == .day ? .day : .weekOfYear
    }

    // MARK: Titles

    /// « 12 nov. » per day, « Semaine du 9 nov. » per week.
    static func bucketTitle(_ date: Date, bucket: StatsBucket, calendar: Calendar) -> String {
        let day = StatsText.dayMonth(date, calendar: calendar, month: .abbreviated)
        return bucket == .day ? day : String(localized: "Semaine du \(day)", bundle: .module)
    }

    /// « Nuit du 12 nov. » per day, « Semaine du 9 nov. » per week.
    static func nightTitle(_ date: Date, bucket: StatsBucket, calendar: Calendar) -> String {
        guard bucket == .day else { return bucketTitle(date, bucket: bucket, calendar: calendar) }
        let day = StatsText.dayMonth(date, calendar: calendar, month: .abbreviated)
        return String(localized: "Nuit du \(day)", bundle: .module)
    }

    // MARK: Readings

    /// The ratio curve: « 12 nov. », « Ratio 1,12 ». The points have no bucket: the rule lands on the day.
    static func ratio(_ points: [StatsPoint], at date: Date, calendar: Calendar) -> StatsChartReading? {
        guard let point = nearest(points, to: date, unit: nil, calendar: calendar, at: \.date) else { return nil }
        let value = PulseFormat.decimal(point.value, maxFractionDigits: 2)
        let spoken = StatsText.ratioPointSpoken(point, calendar: calendar)
        return StatsChartReading(date: point.date, title: StatsText.dayMonth(point.date, calendar: calendar, month: .abbreviated),
                                 lines: [String(localized: "Ratio \(value)", bundle: .module)],
                                 spoken: "\(spoken.label), \(spoken.value)")
    }

    /// The load bars: « Semaine du 9 nov. », then each loaded discipline (« Musculation 2 140 »), or « Aucune
    /// charge ».
    static func load(_ bars: [LoadBar], at date: Date, bucket: StatsBucket, calendar: Calendar) -> StatsChartReading? {
        let unit = unit(of: bucket)
        guard let bar = nearest(bars, to: date, unit: unit, calendar: calendar, at: \.start) else { return nil }
        let parts = [(StatsText.strengthName, bar.strength), (StatsText.runName, bar.run), (StatsText.rideName, bar.ride),
                     (StatsText.activityName, bar.activity)]
            .filter { $0.1 > 0 }
        let none = String(localized: "Aucune charge", bundle: .module)
        let lines = parts.isEmpty ? [none] : parts.map { "\($0.0) \(StatsText.number($0.1))" }
        let when = StatsText.bucketLabel(bar.start, bucket: bucket, calendar: calendar)
        let spokenParts = parts.isEmpty ? [none.lowercased()] : parts.map { "\($0.0) \(StatsText.number($0.1))" }
        return StatsChartReading(date: anchor(bar.start, unit: unit, calendar: calendar),
                                 title: bucketTitle(bar.start, bucket: bucket, calendar: calendar), lines: lines,
                                 spoken: ([when] + spokenParts).joined(separator: ", "))
    }

    /// HRV or resting heart rate: « Nuit du 12 nov. », « 56 ms », « Ligne de base 54 ms ».
    static func baseline(_ points: [BaselinePoint], measure: BiometricMeasure, at date: Date, bucket: StatsBucket,
                         calendar: Calendar) -> StatsChartReading? {
        let unit = unit(of: bucket)
        guard let point = nearest(points, to: date, unit: unit, calendar: calendar, at: \.date) else { return nil }
        var lines = [PulseFormat.integer(point.value, unit: measure.unitSymbol)]
        if let baseline = point.baseline {
            let value = PulseFormat.integer(baseline, unit: measure.unitSymbol)
            lines.append(String(localized: "Ligne de base \(value)", bundle: .module))
        }
        let spoken = StatsText.baselinePointSpoken(measure: measure, point: point, bucket: bucket, calendar: calendar)
        return StatsChartReading(date: anchor(point.date, unit: unit, calendar: calendar),
                                 title: nightTitle(point.date, bucket: bucket, calendar: calendar), lines: lines,
                                 spoken: "\(spoken.label), \(spoken.value)")
    }

    /// Sleep: « Nuit du 12 nov. », « 7 h 12 », then each stage (« Profond 1 h 20 »); a night from before the stages
    /// gives only the deep.
    static func sleep(_ points: [SleepPoint], at date: Date, bucket: StatsBucket, calendar: Calendar) -> StatsChartReading? {
        let unit = unit(of: bucket)
        guard let point = nearest(points, to: date, unit: unit, calendar: calendar, at: \.date) else { return nil }
        let stages: [(String, Double?)] = point.hasStages
            ? [(SleepStage.deep.displayName, point.deepMinutes), (SleepStage.core.displayName, point.coreMinutes),
               (SleepStage.rem.displayName, point.remMinutes),
               (String(localized: "Sans phase", bundle: .module), point.unspecifiedMinutes)]
            : [(SleepStage.deep.displayName, point.deepMinutes.map { min($0, point.asleepMinutes) })]
        let stageLines = stages.compactMap { name, minutes -> String? in
            guard let minutes, minutes.rounded() > 0 else { return nil }
            return "\(name) \(StatsText.duration(minutes: minutes))"
        }
        let spoken = StatsText.sleepPointSpoken(point: point, bucket: bucket, calendar: calendar)
        return StatsChartReading(date: anchor(point.date, unit: unit, calendar: calendar),
                                 title: nightTitle(point.date, bucket: bucket, calendar: calendar),
                                 lines: [StatsText.duration(minutes: point.asleepMinutes)] + stageLines,
                                 spoken: "\(spoken.label), \(spoken.value)")
    }
}

extension BiometricMeasure {
    /// « ms », « bpm »: the written unit, as on the axis and in the tiles.
    var unitSymbol: String {
        switch self {
        case .hrv: "ms"
        case .restingHeartRate: "bpm"
        }
    }
}
