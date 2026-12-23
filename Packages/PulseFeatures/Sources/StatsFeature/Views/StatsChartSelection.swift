import Charts
import PulseDesignSystem
import SwiftUI

extension View {
    /// Touching or dragging on a chart with a date axis draws a vertical rule on the nearest mark and writes its date and values
    /// above it; releasing hides them. `reading` reads the nearest mark to a date (`StatsChartReadings`). Nothing animates: the
    /// rule follows the finger, with or without « Réduire les animations ».
    func statsChartSelection(_ reading: @escaping (Date) -> StatsChartReading?) -> some View {
        modifier(StatsChartSelectionModifier(reading: reading))
    }
}

private struct StatsChartSelectionModifier: ViewModifier {
    let reading: (Date) -> StatsChartReading?
    @State private var selected: Date?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        let current = selected.flatMap(reading)
        content
            .chartXSelection(value: $selected)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if let current, let plotAnchor = proxy.plotFrame, let x = proxy.position(forX: current.date) {
                        let plot = geometry[plotAnchor]
                        StatsSelectionMarker(reading: current, plot: plot, lineX: plot.minX + min(max(x, 0), plot.width),
                                             width: geometry.size.width)
                    }
                }
                // The annotation duplicates the marks and the descriptor VoiceOver already reads: it is silenced, touches pass through.
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .sensoryFeedback(.selection, trigger: current?.date) { _, new in new != nil }
            .onChange(of: current?.date) { previous, _ in
                guard let current else { return }
                // A first point is chosen: the gesture is known, so the chart tip no longer shows (issue #100).
                if previous == nil { StatsTips.performed(.selectChart) }
                // Dragging under VoiceOver (double tap and hold) speaks the mark reached.
                guard voiceOverEnabled else { return }
                PulseAnnouncement.post(current.spoken)
            }
    }
}

/// The rule spans the full height of the plot and the annotation sits at the top, on the side with the most room.
private struct StatsSelectionMarker: View {
    let reading: StatsChartReading
    let plot: CGRect
    let lineX: CGFloat
    let width: CGFloat

    var body: some View {
        let leading = lineX < plot.midX
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(PulsePalette.ink)
                .frame(width: 1, height: plot.height)
                .offset(x: lineX - 0.5, y: plot.minY)
            StatsSelectionLabel(reading: reading)
                .padding(leading ? .leading : .trailing, leading ? lineX + 6 : width - lineX + 6)
                .frame(width: width, alignment: leading ? .leading : .trailing)
                .offset(y: plot.minY)
        }
        .frame(width: width, alignment: .topLeading)
    }
}

/// The date, then one value per line, on a paper label outlined with a hairline.
private struct StatsSelectionLabel: View {
    let reading: StatsChartReading

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
            Text(reading.title)
                .pulseEyebrow(PulsePalette.text2)
            ForEach(reading.lines.indices, id: \.self) { index in
                Text(reading.lines[index])
                    .font(PulseFont.value(.footnote, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(PulsePalette.text)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, PulseSpacing.sm)
        .padding(.vertical, 6)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusMicro))
        .overlay(RoundedRectangle(cornerRadius: PulseMetrics.radiusMicro).strokeBorder(PulsePalette.line))
    }
}
