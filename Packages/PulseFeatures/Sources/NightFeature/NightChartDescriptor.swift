import Foundation
import PulseDesignSystem
import PulseDomain

/// What VoiceOver reads of the hypnogram: one series per stage present, one point per segment (its start and its duration).
enum NightChartDescriptor {
    /// The order of the series: the asleep stages from deepest to lightest, then awake.
    private static let order: [SleepStage] = [.deep, .core, .rem, .asleepUnspecified, .awake]

    /// Only the stages that have their row in the hypnogram: a few seconds with no stage do not make a series.
    static func series(_ night: NightSleep) -> [PulseChartDescriptor.Series] {
        let rows = NightText.hypnogramRows(night)
        return order.filter(rows.contains).compactMap { stage in
            let points = night.segments.filter { $0.stage == stage }.map { segment in
                PulseChartDescriptor.Point(date: segment.start, y: (segment.end.timeIntervalSince(segment.start) / 60).rounded())
            }
            return points.isEmpty ? nil
                : PulseChartDescriptor.Series(name: NightText.stageName(stage, hasStages: night.hasStages), points: points)
        }
    }

    static func hypnogram(_ night: NightSleep, calendar: Calendar) -> PulseChartDescriptor {
        let longest = night.segments.map { $0.end.timeIntervalSince($0.start) / 60 }.max() ?? 0
        return PulseChartDescriptor(
            title: String(localized: "Phases de la nuit", bundle: .module),
            summary: NightText.spokenSummary(night, calendar: calendar),
            xAxis: .dates(title: String(localized: "Début de la phase", bundle: .module)),
            yAxis: .init(title: String(localized: "Durée de la phase", bundle: .module), unit: "",
                         range: 0...max(longest, 1), valueText: { NightText.spokenMinutes(Int($0.rounded())) }),
            series: series(night),
            calendar: calendar)
    }
}
