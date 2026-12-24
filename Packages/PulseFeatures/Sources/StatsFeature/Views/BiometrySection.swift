import Charts
import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The Biometry view (spec M7 §7): fitness age, HRV, resting heart rate, sleep and average score against the previous period,
/// then HRV against its baseline, resting heart rate, sleep per night and days by fitness state.
struct BiometrySection: View {
    let biometry: BiometryStats
    let window: StatsWindow
    /// Opens the Night screen; without it, the Sleep card has no link.
    var onOpenNights: (() -> Void)?
    /// The « Âge de forme » card, at the top of the view: it does not depend on the period. Without it (previews), nothing.
    var fitnessAge: FitnessAgeCard?

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            if let fitnessAge { fitnessAge }
            StatsTileGrid(tiles: tiles)
            BaselineChartCard(title: String(localized: "Variabilité cardiaque et ligne de base", bundle: .module), unit: "ms",
                              measure: .hrv, points: biometry.hrvPoints, style: .points, window: window)
            BaselineChartCard(title: String(localized: "FC au repos", bundle: .module), unit: "bpm",
                              measure: .restingHeartRate, points: biometry.restingPoints, style: .line, window: window)
            SleepChartCard(points: biometry.sleepPoints, deepShare: biometry.deepShare, stageShares: biometry.stageShares,
                           window: window, onOpenNights: onOpenNights)
            CategoriesCard(categories: biometry.categories, window: window)
        }
    }

    private var tiles: [StatsTileContent] {
        let noNight = String(localized: "aucune nuit mesurée sur la période", bundle: .module)
        var sleepDetails = details(biometry.sleepMinutes)
        var sleepSpoken = spokenDetails(biometry.sleepMinutes)
        // « profond 18 % · paradoxal 22 % · léger 60 % » on nights that have their stages, otherwise « profond 19 % »; a share
        // rounded to 0% is neither written nor spoken, as in the chart summary.
        let shares = StatsText.sleepShareParts(deepShare: biometry.deepShare, stageShares: biometry.stageShares,
                                               order: [.deep, .rem, .core])
        if !shares.isEmpty {
            sleepDetails.insert(shares.joined(separator: " · "), at: 0)
            sleepSpoken.insert(shares.joined(separator: ", "), at: 0)
        }
        return [
            StatsTileContent(title: String(localized: "Variabilité cardiaque moyenne", bundle: .module),
                             value: biometry.hrv.map { PulseFormat.integer($0.value, unit: "ms") },
                             details: details(biometry.hrv), emptyReason: noNight,
                             spokenValue: biometry.hrv.map { BiometricMeasure.hrv.spoken($0.value) },
                             spokenDetails: spokenDetails(biometry.hrv)),
            StatsTileContent(title: String(localized: "FC au repos", bundle: .module),
                             value: biometry.restingHeartRate.map { PulseFormat.integer($0.value, unit: "bpm") },
                             details: details(biometry.restingHeartRate), emptyReason: noNight,
                             spokenTitle: BiometricMeasure.restingHeartRate.spokenName,
                             spokenValue: biometry.restingHeartRate.map { BiometricMeasure.restingHeartRate.spoken($0.value) },
                             spokenDetails: spokenDetails(biometry.restingHeartRate)),
            StatsTileContent(title: String(localized: "Sommeil moyen", bundle: .module),
                             value: biometry.sleepMinutes.map { StatsText.duration(minutes: $0.value) },
                             details: sleepDetails, emptyReason: SleepChartCard.emptyReason,
                             spokenValue: biometry.sleepMinutes.map { StatsText.durationSpoken(minutes: $0.value) },
                             spokenDetails: sleepSpoken),
            StatsTileContent(title: String(localized: "Récupération moyenne", bundle: .module),
                             value: biometry.score.map { PulseFormat.integer($0.value, unit: nil) },
                             details: details(biometry.score),
                             emptyReason: String(localized: "aucun score du matin sur la période", bundle: .module),
                             spokenValue: biometry.score.map { PulseSpoken.outOf(Int($0.value.rounded()), 100) },
                             spokenDetails: spokenDetails(biometry.score))
        ]
    }

    private func details(_ comparison: StatsComparison?) -> [String] {
        window.comparisonText(comparison).map { [$0] } ?? []
    }

    private func spokenDetails(_ comparison: StatsComparison?) -> [String] {
        StatsText.comparisonSpoken(comparison, days: window.period.days).map { [$0] } ?? []
    }
}

// MARK: - HRV and resting heart rate

/// One value per night (per week over a year) and its dashed baseline, which the sentence under the legend explains. HRV is
/// read as points, resting heart rate as a line.
private struct BaselineChartCard: View {
    enum Style {
        case points
        case line
    }

    let title: String
    /// The unit written on the value axis.
    let unit: String
    let measure: BiometricMeasure
    let points: [BaselinePoint]
    let style: Style
    let window: StatsWindow
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 160

    var body: some View {
        StatsChartCard(title: title, spokenTitle: measure.spokenName) {
            if points.isEmpty {
                StatsEmptyNote(reason: String(localized: "aucune nuit mesurée sur la période", bundle: .module))
            } else {
                chart
                // Each series sample is its drawing: points or a curve, the baseline dashed.
                StatsLegend(samples: [
                    StatsLegendEntry(label: String(localized: "Mesure", bundle: .module),
                                     sample: style == .points ? .point : .line, style: StatsInk.full),
                    StatsLegendEntry(label: String(localized: "Ligne de base", bundle: .module), sample: .dashedLine,
                                     style: StatsInk.medium)
                ])
                // The legend is silent for VoiceOver; this sentence, though, is read.
                StatsNote(text: measure.baselineNote)
            }
        }
    }

    private var chart: some View {
        let bucket = window.period.chartBucket
        let dateUnit = window.unit(of: bucket)
        let dateLabel = StatsText.nightAxisName(bucket)
        let valueLabel = measure.spokenName
        return Chart {
            ForEach(points) { point in
                if let baseline = point.baseline {
                    LineMark(x: .value(dateLabel, point.date, unit: dateUnit), y: .value(valueLabel, baseline),
                             series: .value(String(localized: "Série", bundle: .module), "baseline"))
                        .foregroundStyle(StatsInk.medium)
                        .lineStyle(StatsStroke.baseline)
                        .accessibilityHidden(true)
                }
                switch style {
                case .points:
                    let spoken = StatsText.baselinePointSpoken(measure: measure, point: point, bucket: bucket,
                                                               calendar: window.calendar)
                    PointMark(x: .value(dateLabel, point.date, unit: dateUnit), y: .value(valueLabel, point.value))
                        .foregroundStyle(StatsInk.full)
                        .symbolSize(28)
                        .accessibilityLabel(spoken.label)
                        .accessibilityValue(spoken.value)
                case .line:
                    // Resting heart rate is a curve: only the line is drawn, the descriptor gives each value.
                    LineMark(x: .value(dateLabel, point.date, unit: dateUnit), y: .value(valueLabel, point.value),
                             series: .value(String(localized: "Série", bundle: .module), "value"))
                        .foregroundStyle(StatsInk.full)
                        .lineStyle(StatsStroke.curve)
                        .accessibilityHidden(true)
                }
            }
            // The curve has no point per night: its last point is read, with its date; the descriptor gives the rest.
            if style == .line, let last = points.last {
                let spoken = StatsText.baselinePointSpoken(measure: measure, point: last, bucket: bucket, calendar: window.calendar)
                PointMark(x: .value(dateLabel, last.date, unit: dateUnit), y: .value(valueLabel, last.value))
                    .foregroundStyle(StatsInk.full)
                    .symbolSize(36)
                    .accessibilityLabel(spoken.label)
                    .accessibilityValue(spoken.value)
            }
        }
        .statsPinnedDomain(window)
        .chartYScale(domain: .automatic(includesZero: false))
        .statsAxes(calendar: window.calendar, yUnit: unit)
        .statsChartSelection { StatsChartReadings.baseline(points, measure: measure, at: $0, bucket: bucket, calendar: window.calendar) }
        .frame(height: chartHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(StatsText.baselineSummary(measure: measure, points: points, period: window.period))
        .accessibilityChartDescriptor(StatsChartDescriptors.baseline(measure: measure, points: points, window: window))
    }
}

// MARK: - Sleep

/// The hours slept per night. A bar with stages stacks bottom to top: deep, light, REM, no stage, each with its own ink
/// pattern, the one from the Night screen. A bar from before the stages keeps the old split: solid deep at the bottom, the
/// rest in pale ink above.
private struct SleepChartCard: View {
    let points: [SleepPoint]
    let deepShare: Double?
    let stageShares: StageShares?
    let window: StatsWindow
    var onOpenNights: (() -> Void)?
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 160

    static var emptyReason: String { String(localized: "aucune nuit de sommeil mesurée sur la période", bundle: .module) }

    var body: some View {
        StatsChartCard(title: String(localized: "Sommeil", bundle: .module)) {
            if points.isEmpty {
                StatsEmptyNote(reason: Self.emptyReason)
            } else {
                chart
                StatsLegend(patterns: legend)
            }
            if let onOpenNights {
                Button(action: onOpenNights) {
                    Label(String(localized: "Voir les nuits", bundle: .module), systemImage: "moon.zzz")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PulsePalette.text)
            }
        }
    }

    /// Only the slices really drawn over the period (see `SleepChartLayers.legend`).
    private var legend: [(label: String, pattern: InkPattern)] {
        SleepChartLayers.legend(of: points)
    }

    private var chart: some View {
        let bucket = window.period.chartBucket
        let unit = window.unit(of: bucket)
        let dateLabel = StatsText.nightAxisName(bucket)
        let hoursLabel = String(localized: "Heures de sommeil", bundle: .module)
        return Chart(points) { point in
            let spoken = StatsText.sleepPointSpoken(point: point, bucket: bucket, calendar: window.calendar)
            let layers = SleepChartLayers.marks(of: point)
            // The whole bar is read once, on its first slice, with the total and the stages; the others are silent.
            ForEach(layers) { layer in
                // The mark is not visible: it carries the scale, touch reading and VoiceOver. The patterns are drawn
                // on top, in a single pass (`SleepBarPatterns`).
                BarMark(x: .value(dateLabel, point.date, unit: unit), yStart: .value(hoursLabel, layer.start),
                        yEnd: .value(hoursLabel, layer.end), width: .ratio(SleepBarPatterns.widthRatio))
                    .foregroundStyle(.clear)
                    .accessibilityLabel(spoken.label)
                    .accessibilityValue(spoken.value)
                    .accessibilityHidden(layer.id != layers.first?.id)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    SleepBarPatterns(points: points, unit: unit, calendar: window.calendar, plot: geometry[anchor], proxy: proxy)
                }
            }
        }
        .statsPinnedDomain(window)
        .statsAxes(calendar: window.calendar, yUnit: "h")
        .statsChartSelection { StatsChartReadings.sleep(points, at: $0, bucket: bucket, calendar: window.calendar) }
        .frame(height: chartHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(StatsText.sleepSummary(points: points, deepShare: deepShare, stageShares: stageShares,
                                                   period: window.period, calendar: window.calendar))
        .accessibilityChartDescriptor(StatsChartDescriptors.sleep(points: points, deepShare: deepShare, stageShares: stageShares,
                                                                  window: window))
    }
}

/// The sleep bars, drawn in a single `Canvas` over the plot area: each slice with the pattern of its stage, at the exact place
/// of its mark (same date unit, same share of the width).
private struct SleepBarPatterns: View {
    /// The share of the date unit that the bar occupies; the invisible mark takes the same.
    static let widthRatio = 0.8

    let points: [SleepPoint]
    let unit: Calendar.Component
    let calendar: Calendar
    let plot: CGRect
    let proxy: ChartProxy

    var body: some View {
        Canvas { context, _ in
            // A week bar dated on the Monday before the period does not spill over the axis.
            context.clip(to: Path(plot))
            for point in points {
                guard let interval = calendar.dateInterval(of: unit, for: point.date),
                      let start = proxy.position(forX: interval.start), let end = proxy.position(forX: interval.end) else { continue }
                let width = (end - start) * Self.widthRatio
                let minX = plot.minX + (start + end) / 2 - width / 2
                for layer in SleepChartLayers.layers(of: point) {
                    guard let bottom = proxy.position(forY: layer.start), let top = proxy.position(forY: layer.end) else { continue }
                    let rect = CGRect(x: minX, y: plot.minY + top, width: width, height: bottom - top)
                    layer.pattern.fill(rect, in: &context, cornerRadius: 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Days by fitness state

/// The number of days per fitness category, as horizontal ink bars: the name is always written.
///
/// SwiftUI rows rather than a `Chart`: the Swift Charts Y axis put each name on the upper edge of its band, under the bar of
/// the previous row. Here the name and the number of days share one line, the bar is below.
private struct CategoriesCard: View {
    let categories: [CategoryCount]
    let window: StatsWindow
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 10
    @ScaledMetric(relativeTo: .body) private var rowSpacing: CGFloat = 14

    var body: some View {
        StatsChartCard(title: String(localized: "Journées par état de forme", bundle: .module)) {
            if categories.allSatisfy({ $0.days == 0 }) {
                StatsEmptyNote(reason: String(localized: "aucun score du matin sur la période", bundle: .module))
            } else {
                rows
            }
        }
    }

    private var rows: some View {
        let maxDays = max(categories.map(\.days).max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: rowSpacing) {
            ForEach(categories) { count in
                row(count, fraction: CGFloat(count.days) / CGFloat(maxDays))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(StatsText.categoriesSummary(categories, period: window.period))
        .accessibilityChartDescriptor(StatsChartDescriptors.categories(categories, window: window))
    }

    private func row(_ count: CategoryCount, fraction: CGFloat) -> some View {
        let spoken = StatsText.categorySpoken(count)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(count.category.localizedName)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("\(count.days)")
                    .font(PulseFont.value(.subheadline, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(PulsePalette.text)
            }
            // The background stays visible at zero days: the category exists, it is simply empty over the period.
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(StatsInk.zone)
                    RoundedRectangle(cornerRadius: 2).fill(StatsInk.full)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: barHeight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken.label)
        .accessibilityValue(spoken.value)
    }
}

#if DEBUG
#Preview("Biometrics, 30 days") {
    StatsSectionPreview(period: .month) { snapshot, window in BiometrySection(biometry: snapshot.biometry, window: window) }
}

#Preview("Biometrics, 1 year") {
    StatsSectionPreview(period: .year) { snapshot, window in BiometrySection(biometry: snapshot.biometry, window: window) }
}

#Preview("Biometrics, no history") {
    StatsSectionPreview(withHistory: false) { snapshot, window in BiometrySection(biometry: snapshot.biometry, window: window) }
}

#Preview("Biometrics, accessibility 3") {
    StatsSectionPreview(period: .month) { snapshot, window in BiometrySection(biometry: snapshot.biometry, window: window) }
        .dynamicTypeSize(.accessibility3)
}
#endif
