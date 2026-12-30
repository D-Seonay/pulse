import Charts
import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// What the sections know about the displayed period: its interval (the domain of the curves) and the calendar of the buckets.
struct StatsWindow {
    let period: StatsPeriod
    let interval: DateInterval
    let calendar: Calendar

    init(period: StatsPeriod, now: Date, calendar: Calendar) {
        self.period = period
        self.interval = period.interval(now: now, calendar: calendar)
        self.calendar = calendar
    }

    /// The domain of the curves: the interval of the period, so a week point dated on the previous Monday does not stretch the axis.
    var domain: ClosedRange<Date> { interval.start...interval.end }

    /// The last day of the period: today.
    var today: Date { calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end }

    /// The unit of a curve or bar bucket.
    func unit(of bucket: StatsBucket) -> Calendar.Component {
        StatsChartReadings.unit(of: bucket)
    }

    /// « +6 % vs 30 j préc. », « +6 % vs an préc. » over a year: the comparison written on one line; `nil` without a previous
    /// period. VoiceOver says the long form (`StatsText.comparisonSpoken`).
    func comparisonText(_ comparison: StatsComparison?) -> String? {
        StatsText.comparisonShort(comparison, days: period.days)
    }
}

/// A tile with a figure: the label, the big thin figure and its details; without a value, « Pas assez de données » (or a more
/// fitting title) and the reason.
struct StatsTileContent: Identifiable {
    let title: String
    let value: String?
    var details: [String] = []
    /// Why the value is missing, shown under the empty title.
    let emptyReason: String
    /// The title shown without a value: « Pas assez de données », except when the absence is a fact (« Pas encore de semaine
    /// réussie »).
    var emptyTitle: String = StatsEmptyNote.title
    /// What VoiceOver says in place of the written text when it carries an abbreviation or a unit (« 58 bpm »).
    var spokenTitle: String?
    var spokenValue: String?
    var spokenDetails: [String]?

    var id: String { title }
}

/// The tiles in two columns (or three, tighter: `columns`), a single one at accessibility sizes (like the home trends). The
/// tiles of a same row take the height of the tallest. The only Stats pattern for missing data: the tile stays in place and
/// says why (`StatsEmptyNote`), never a zero or a hole.
struct StatsTileGrid: View {
    let tiles: [StatsTileContent]
    var columns = 2
    /// The lines of a title in a row of three (see `StatsTile.compactTitleLines`).
    var compactTitleLines = 1
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: columnCount > 2 ? PulseSpacing.sm : 10) {
                    ForEach(rows[index]) {
                        StatsTile(content: $0, isCompact: columnCount > 2, compactTitleLines: compactTitleLines)
                    }
                    // An incomplete row keeps the width of one column for its tile.
                    ForEach(rows[index].count..<columnCount, id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
                // The row takes the height of its tallest tile, which the others fill.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // Above the default text size, a row of three goes to two: its titles wrap freely there and a single word wider than a
    // third of the row (« RÉGULARITÉ ») broke in the middle.
    private var columnCount: Int {
        if dynamicTypeSize.isAccessibilitySize { return 1 }
        return columns > 2 && dynamicTypeSize > .large ? 2 : columns
    }

    private var rows: [[StatsTileContent]] {
        stride(from: 0, to: tiles.count, by: columnCount).map { Array(tiles[$0..<min($0 + columnCount, tiles.count)]) }
    }
}

/// A tile: the number in large type and its unit in small type on the same baseline (`ValueUnitText`). VoiceOver reads it
/// as one sentence. `isCompact`: a tile in a row of three, with a smaller figure and tighter margins.
struct StatsTile: View {
    let content: StatsTileContent
    var isCompact = false
    /// The lines of the title of a compact tile. At two, each tile of the row reserves two lines: a short title
    /// (« Régularité ») leaves the second one empty and the figures stay aligned.
    var compactTitleLines = 1
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 34
    @ScaledMetric(relativeTo: .largeTitle) private var compactValueSize: CGFloat = 26
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes, neither the value nor the title shrinks or gets cut: the tile grows.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                // In a row of three, the title fits on one line (or two, `compactTitleLines`): the three figures stay aligned. A
                // shrunk or shorter title keeps the reserved height: the neighboring figures stay at the same height.
                // Above the default text size, the title wraps freely rather than shrinking into its lines: in a row of three, a
                // capped title was cut as the text grew (#356). The figures of the row may then no longer line up.
                let titleWraps = isLarge || dynamicTypeSize > .large
                let reservesTwoLines = isCompact && !titleWraps && compactTitleLines > 1
                ZStack(alignment: .topLeading) {
                    Text(verbatim: reservesTwoLines ? "0\n0" : "0").pulseEyebrow().hidden()
                    Text(content.title)
                        .pulseEyebrow()
                        .lineLimit(titleWraps ? nil : (isCompact ? compactTitleLines : 2))
                        .minimumScaleFactor(titleWraps ? 1 : (isCompact && compactTitleLines == 1 ? 0.7 : 0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let value = content.value {
                    ValueUnitText.text(value, size: isCompact && !isLarge ? compactValueSize : valueSize, unitFont: .subheadline)
                        .lineLimit(isLarge ? nil : 1)
                        .minimumScaleFactor(isLarge ? 1 : 0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(content.details, id: \.self) { detail in
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    StatsEmptyNote(reason: content.emptyReason, heading: content.emptyTitle)
                        .padding(.top, PulseSpacing.xs)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.tileSpoken(content))
    }
}

/// « Pas assez de données » and its reason, in place of a figure or a chart: never a zero (spec M7 §2).
struct StatsEmptyNote: View {
    let reason: String
    var heading: String = StatsEmptyNote.title

    nonisolated static var title: String { String(localized: "Pas assez de données", bundle: .module) }

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
            Text(heading)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
            Text(reason)
                .font(.caption)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A small note: what the chosen period changes or not in a view, or what a figure means (« Charge = minutes × effort ressenti »).
struct StatsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The card of a chart: its instrument label, a value or a chevron on the right, then the chart. At accessibility sizes,
/// the value moves under the title. `spokenTitle` says the title when it carries an abbreviation (« FC au repos »).
struct StatsChartCard<Content: View>: View {
    let title: String
    var spokenTitle: String?
    var trailing: String?
    /// A chevron on the right of the title: the whole card opens a detail.
    var showsChevron = false
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                header
                content
            }
        }
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PulseSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PulseSpacing.sm))
        return layout {
            Text(title)
                .pulseEyebrow(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(spokenTitle ?? title)
                .accessibilityAddTraits(.isHeader)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: PulseSpacing.sm) }
            if let trailing {
                Text(trailing)
                    .font(PulseFont.value(.headline))
                    .foregroundStyle(PulsePalette.text)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The common chart axes: dashed hairlines, gray labels, dates as « 12 nov. ».
extension View {
    func statsAxes(calendar: Calendar) -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(PulsePalette.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel().foregroundStyle(PulsePalette.muted)
            }
        }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
    }

    /// The same axes, with the unit of the values on the vertical axis (« 60 ms », « 7 h »).
    func statsAxes(calendar: Calendar, yUnit: String) -> some View {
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
                    Text(value.as(Double.self).map { "\(PulseFormat.decimal($0, maxFractionDigits: 1)) \(yUnit)" } ?? "")
                }
                .foregroundStyle(PulsePalette.muted)
            }
        }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
    }
}

extension View {
    /// Bounds the date axis to the period and clips the chart area: a week point or bar dated on the Monday before the period
    /// does not spill over the axis labels.
    func statsPinnedDomain(_ window: StatsWindow) -> some View {
        chartXScale(domain: window.domain)
            .chartPlotStyle { $0.clipped() }
    }
}

/// The ink levels of the series: the most important one in full ink, the others lighter and lighter. A series that carries
/// information reaches 3:1 against the paper (`StatsInkContrastTests`); only `zone`, a background also said by the text, stays
/// paler.
enum StatsInk {
    static let fullOpacity = 1.0
    static let mediumOpacity = 0.72
    static let lightOpacity = 0.5
    static let zoneOpacity = 0.07
    /// The five attendance levels: level 0 is the grid background, levels 1 to 4 are more and more inked.
    static let attendanceOpacities = [zoneOpacity, 0.5, 0.67, 0.83, 1.0]

    static let full = PulsePalette.ink
    static let medium = PulsePalette.ink.opacity(mediumOpacity)
    static let light = PulsePalette.ink.opacity(lightOpacity)
    static let zone = PulsePalette.ink.opacity(zoneOpacity)
}
