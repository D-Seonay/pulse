import Charts
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The ink of the curve: the trend solid, the weigh-ins lighter but at 3:1 against the paper and the card (WCAG 1.4.11).
enum WeightInk {
    static let trendOpacity = 1.0
    static let weighInOpacity = 0.6
    static let trend = PulsePalette.ink.opacity(trendOpacity)
    static let weighIn = PulsePalette.ink.opacity(weighInOpacity)
    /// The goal: the same ink as the weigh-ins, dashed to stand apart without color.
    static let goal = PulsePalette.ink.opacity(weighInOpacity)
    static let goalDash: [CGFloat] = [5, 4]
}

/// The audio graph descriptor of the weight: the trend and the weigh-ins, the axes and the summary spoken in French. The
/// values are in the displayed unit (kilos or pounds), like the curve.
enum WeightChartDescriptor {
    static func make(weighed: [WeightDay], line: [StatsPoint], current: Double?, target: Double? = nil, calendar: Calendar,
                     today: Date, units: PulseUnits = .current) -> PulseChartDescriptor {
        let shown = { (kilograms: Double) in units.displayedWeight(kilograms: kilograms) }
        let values = weighed.map { shown($0.weightKg) } + line.map { shown($0.value) } + (target.map { [shown($0)] } ?? [])
        // The goal is a straight line: one point on the first and the last weighed day.
        let span = [weighed.map(\.date).min(), weighed.map(\.date).max()].compactMap { $0 }
        let goalSeries = target.map { kilograms in
            [PulseChartDescriptor.Series(name: String(localized: "Objectif", bundle: .module),
                                         points: span.map { .init(date: $0, y: shown(kilograms)) })]
        } ?? []
        let (low, high) = (values.min() ?? 0, values.max() ?? 0)
        return PulseChartDescriptor(
            title: String(localized: "Poids sur 90 jours", bundle: .module),
            summary: [ProfileText.weightChartSummary(weighed: weighed, current: current, calendar: calendar, today: today),
                      ProfileText.goalLineSpoken(target: target, current: current)].compactMap { $0 }.joined(separator: ", "),
            xAxis: .dates(title: String(localized: "Jour", bundle: .module)),
            yAxis: .init(title: ProfileUnits.weightFieldLabel(units: units), unit: "",
                         range: low < high ? low...high : (low - 1)...(high + 1),
                         valueText: { spokenValue($0, units: units) }),
            series: [.init(name: String(localized: "Tendance", bundle: .module),
                           points: line.map { .init(date: $0.date, y: shown($0.value)) }),
                     .init(name: String(localized: "Pesées", bundle: .module),
                           points: weighed.map { .init(date: $0.date, y: shown($0.weightKg)) })] + goalSeries,
            calendar: calendar)
    }

    /// « 78,4 kilos » for an axis value, already in the displayed unit; « indisponible » for a non-finite value.
    private static func spokenValue(_ value: Double, units: PulseUnits) -> String {
        value.isFinite ? PulseSpoken.displayedWeight(value, units: units) : ProfileText.weightSpoken(value)
    }
}

/// The last 90 days: one point per weighed day, the 7-day trend line and, if there is one, the dashed goal. The date domain
/// is pinned to the 90 days and the chart area clipped, like the Stats curves.
struct WeightChart: View {
    static let days = 90

    let trend: WeightTrend
    /// The target weight, in kilos; nil without a goal.
    var targetWeightKg: Double?
    let calendar: Calendar
    let today: Date
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 180

    var body: some View {
        let weighed = trend.days.filter { domain.contains($0.date) }
        if weighed.isEmpty {
            ProfileEmptyNote(heading: String(localized: "Aucune pesée sur 90 jours", bundle: .module), reason: emptyReason)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                chart(weighed: weighed, line: trend.trendPoints.filter { domain.contains($0.date) })
                legend
            }
        }
    }

    /// From the start of the day, 89 days before today, to the start of tomorrow.
    private var domain: ClosedRange<Date> {
        let start = calendar.startOfDay(for: today)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? today
        return (calendar.date(byAdding: .day, value: 1 - Self.days, to: start) ?? start)...end
    }

    private var emptyReason: String {
        guard let last = trend.lastMeasured else {
            return String(localized: "ajoute une pesée ou autorise le poids dans Apple Santé", bundle: .module)
        }
        let day = ProfileText.shortDate(last, calendar: calendar, today: today)
        return String(localized: "dernière pesée le \(day)", bundle: .module)
    }

    private func chart(weighed: [WeightDay], line: [StatsPoint]) -> some View {
        let dateLabel = String(localized: "Jour", bundle: .module)
        let units = PulseUnits.current
        let weightLabel = ProfileUnits.weightFieldLabel(units: units)
        let curveName = String(localized: "Courbe", bundle: .module)
        let summary = [ProfileText.weightChartSummary(weighed: weighed, current: trend.current, calendar: calendar, today: today),
                       ProfileText.goalLineSpoken(target: targetWeightKg, current: trend.current)]
            .compactMap { $0 }.joined(separator: ", ")
        return Chart {
            // The goal, under the curve and the weigh-ins: it enters the weight domain, so it stays visible even far from the weigh-ins.
            if let target = targetWeightKg {
                RuleMark(y: .value(weightLabel, units.displayedWeight(kilograms: target)))
                    .foregroundStyle(WeightInk.goal)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: WeightInk.goalDash))
                    .accessibilityLabel(String(localized: "Objectif", bundle: .module))
                    .accessibilityValue(ProfileText.weightSpoken(target))
            }
            // The curve is decorative: the summary and the descriptor give the trend, and each weigh-in is read once, with its date.
            ForEach(line) { point in
                LineMark(x: .value(dateLabel, point.date, unit: .day),
                         y: .value(weightLabel, units.displayedWeight(kilograms: point.value)),
                         series: .value(curveName, String(localized: "Tendance", bundle: .module)))
                    .foregroundStyle(WeightInk.trend)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .accessibilityHidden(true)
            }
            ForEach(weighed) { day in
                let spoken = ProfileText.weightPointSpoken(day, calendar: calendar, today: today)
                PointMark(x: .value(dateLabel, day.date, unit: .day),
                          y: .value(weightLabel, units.displayedWeight(kilograms: day.weightKg)))
                    .foregroundStyle(WeightInk.weighIn)
                    .symbolSize(24)
                    .accessibilityLabel(spoken.label)
                    .accessibilityValue(spoken.value)
            }
        }
        .chartXScale(domain: domain)
        .chartPlotStyle { $0.clipped() }
        .chartYScale(domain: .automatic(includesZero: false))
        .weightAxes(calendar: calendar, units: units)
        .frame(height: chartHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
        .accessibilityChartDescriptor(WeightChartDescriptor.make(weighed: weighed, line: line, current: trend.current,
                                                                 target: targetWeightKg, calendar: calendar, today: today,
                                                                 units: units))
    }

    /// « Pesée » and « Tendance sur 7 jours » side by side, one under the other when the width is short.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { legendItems }
            VStack(alignment: .leading, spacing: 6) { legendItems }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var legendItems: some View {
        legendItem(String(localized: "Pesée", bundle: .module)) {
            Circle().fill(WeightInk.weighIn).frame(width: 7, height: 7)
        }
        legendItem(String(localized: "Tendance sur 7 jours", bundle: .module)) {
            Capsule().fill(WeightInk.trend).frame(width: 14, height: 2)
        }
        if targetWeightKg != nil {
            legendItem(String(localized: "Objectif", bundle: .module)) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 1))
                    path.addLine(to: CGPoint(x: 14, y: 1))
                }
                .stroke(WeightInk.goal, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: 14, height: 2)
            }
        }
    }

    private func legendItem(_ label: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark()
            Text(label)
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
        }
    }
}

private extension View {
    /// The axes of the Stats curves: dashed gridlines, gray labels, dates as « 12 nov. », weights as « 78 kg » (the axis values
    /// are already in the displayed unit).
    func weightAxes(calendar: Calendar, units: PulseUnits) -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(PulsePalette.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel {
                    Text(value.as(Double.self).map { units.displayedWeightText($0, maxFractionDigits: 1) } ?? "")
                }
                .foregroundStyle(PulsePalette.muted)
            }
        }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
    }
}
