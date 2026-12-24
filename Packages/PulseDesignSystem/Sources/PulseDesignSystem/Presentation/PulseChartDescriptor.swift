import Accessibility
import Foundation
import SwiftUI

/// The audio chart descriptor of an app chart: VoiceOver reads it as a summary, then plays it as sounds (Audio Graphs)
/// and details it point by point. Axes and series are in French, dates spelled out (« 28 octobre »), values with their
/// unit spelled out (« 80 kilos »).
/// To put on a chart: `.accessibilityChartDescriptor(PulseChartDescriptor(...))`.
public struct PulseChartDescriptor: AXChartDescriptorRepresentable {
    /// The horizontal axis: dates, or categories in a given order.
    public enum XAxis: Sendable {
        case dates(title: String)
        case categories(title: String, names: [String])
    }

    /// The vertical axis: its title, the unit spelled out (« kilos », « séances ») and the range of values.
    /// `valueText` says a value its own way (« 1 kilo », « 2 séances »: the plural follows the value); without it, the value
    /// is followed by `unit`.
    public struct YAxis: Sendable {
        public let title: String
        public let unit: String
        public let range: ClosedRange<Double>
        public let valueText: (@Sendable (Double) -> String)?

        public init(title: String, unit: String, range: ClosedRange<Double>, valueText: (@Sendable (Double) -> String)? = nil) {
            self.title = title
            self.unit = unit
            self.range = range
            self.valueText = valueText
        }

        /// What VoiceOver says for an axis value.
        func spoken(_ value: Double) -> String {
            valueText?(value) ?? PulseChartDescriptor.speak(value: value, unit: unit)
        }
    }

    /// The position of a point on the horizontal axis.
    public enum XValue: Sendable {
        case date(Date)
        case category(String)
    }

    /// A point: its position on the horizontal axis and its value.
    public struct Point: Sendable {
        public let x: XValue
        public let y: Double

        public init(date: Date, y: Double) {
            x = .date(date)
            self.y = y
        }

        public init(category: String, y: Double) {
            x = .category(category)
            self.y = y
        }
    }

    public struct Series: Sendable {
        public let name: String
        public let points: [Point]

        public init(name: String, points: [Point]) {
            self.name = name
            self.points = points
        }
    }

    private let title: String
    private let summary: String
    private let xAxis: XAxis
    private let yAxis: YAxis
    private let series: [Series]
    private let calendar: Calendar

    public init(title: String, summary: String, xAxis: XAxis, yAxis: YAxis, series: [Series], calendar: Calendar = .current) {
        self.title = title
        self.summary = summary
        self.xAxis = xAxis
        self.yAxis = yAxis
        self.series = series
        self.calendar = calendar
    }

    public func makeChartDescriptor() -> AXChartDescriptor {
        let usable = series.map { Series(name: $0.name, points: $0.points.filter { $0.y.isFinite }) }
        return AXChartDescriptor(
            title: title,
            summary: spokenSummary(usable),
            xAxis: makeXAxis(usable),
            yAxis: AXNumericDataAxisDescriptor(
                title: yAxis.title, range: yAxis.range, gridlinePositions: [],
                valueDescriptionProvider: { [yAxis] in yAxis.spoken($0) }
            ),
            series: usable.map(makeSeries)
        )
    }

    /// The given summary, followed by « Pas assez de données » when no series has two points: a trend does not exist.
    private func spokenSummary(_ usable: [Series]) -> String {
        guard !usable.contains(where: { $0.points.count >= 2 }) else { return summary }
        let notEnough = String(localized: "Pas assez de données.", bundle: .module)
        return summary.isEmpty ? notEnough : "\(summary) \(notEnough)"
    }

    private func makeXAxis(_ usable: [Series]) -> any AXDataAxisDescriptor {
        switch xAxis {
        case .dates(let title):
            let seconds = usable.flatMap(\.points).compactMap { point -> Double? in
                if case .date(let date) = point.x { date.timeIntervalSince1970 } else { nil }
            }
            // An empty range (no point or a single one) is at least one day: the axis stays readable.
            let lower = seconds.min() ?? 0
            let upper = max(seconds.max() ?? lower, lower + 86_400)
            return AXNumericDataAxisDescriptor(
                title: title, range: lower...upper, gridlinePositions: [],
                valueDescriptionProvider: { [calendar] in
                    PulseSpoken.date(Date(timeIntervalSince1970: $0), calendar: calendar)
                }
            )
        case .categories(let title, let names):
            return AXCategoricalDataAxisDescriptor(title: title, categoryOrder: names)
        }
    }

    private func makeSeries(_ series: Series) -> AXDataSeriesDescriptor {
        let isContinuous: Bool
        if case .dates = xAxis { isContinuous = true } else { isContinuous = false }
        let points = series.points.map { point in
            switch point.x {
            case .date(let date): AXDataPoint(x: date.timeIntervalSince1970, y: point.y)
            case .category(let name): AXDataPoint(x: name, y: point.y)
            }
        }
        return AXDataSeriesDescriptor(name: series.name, isContinuous: isContinuous, dataPoints: points)
    }

    /// « 80 kilos », « 62,5 kilos »; just the number without a unit.
    static func speak(value: Double, unit: String) -> String {
        let number = PulseFormat.grouped(value, maxFractionDigits: 2)
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}
