import SwiftUI

/// The training load bar (7 d / 28 d ratio) as a row of dots, the same in the app (`LoadGauge`) and in the widgets: hollow
/// when under-loaded, filled in the optimal zone, gray in caution, the signal color in risk. The dots already passed light
/// up and an outlined ring marks the ratio. When unlit, the risk dots stay gray: the signal only lights up if the ratio
/// enters the risk zone.
///
/// With `pulseMonochrome` (tinted, clear or standby widget), everything is drawn in the foreground ink: the ring, the dot
/// and the square tell under-load, optimal zone and risk apart, a lower opacity marks caution.
public struct LoadGaugeBar: View {
    /// The zones of `LoadGaugeGeometry.zoneBounds`, in the order of the bar.
    enum Zone: Int, CaseIterable, Sendable {
        case underTraining
        case optimal
        case elevated
        case risk
    }

    /// The shape of a dot of the bar.
    enum DotShape: Sendable, Equatable {
        case ring
        case disc
        case square
    }

    private let ratio: Double?
    private let dotCount: Int
    private let markerDiameter: CGFloat
    @Environment(\.pulseMonochrome) private var isMonochrome

    /// `ratio` at `nil`: no ratio yet, the bar stays unlit and without a marker. `markerDiameter` also gives its height.
    public init(ratio: Double?, dotCount: Int = 34, markerDiameter: CGFloat = 20) {
        self.ratio = ratio
        self.dotCount = max(dotCount, 1)
        self.markerDiameter = markerDiameter
    }

    public var body: some View {
        Canvas { context, size in
            // A separate layer: the marker cuts out the dots there without punching through what sits under the bar.
            context.drawLayer { layer in
                drawDots(in: &layer, size: size)
                if let position {
                    drawMarker(at: position, in: &layer, size: size)
                }
            }
        }
        .frame(height: markerDiameter)
        .accessibilityHidden(true)
    }

    /// The position of the ratio on the bar, between 0 and 1; `nil` without a ratio.
    private var position: Double? {
        ratio.map { LoadGaugeGeometry.fraction(ratio: $0) }
    }

    private func drawDots(in context: inout GraphicsContext, size: CGSize) {
        let step = size.width / CGFloat(dotCount)
        let radius = min(step * 0.32, 3.2)
        let midY = size.height / 2
        for index in 0..<dotCount {
            let fraction = (Double(index) + 0.5) / Double(dotCount)
            let zone = Self.zone(for: fraction)
            let lit = position.map { fraction <= $0 } ?? false
            let centerX = step * (CGFloat(index) + 0.5)
            let rect = CGRect(x: centerX - radius, y: midY - radius, width: 2 * radius, height: 2 * radius)
            var dot = context
            dot.opacity = Self.opacity(for: zone, lit: lit, monochrome: isMonochrome)
            let shading: GraphicsContext.Shading = isMonochrome ? .foreground : .color(Self.color(for: zone, lit: lit))
            switch Self.shape(for: zone, monochrome: isMonochrome) {
            case .ring:
                dot.stroke(Path(ellipseIn: rect), with: shading, lineWidth: 1)
            case .disc:
                dot.fill(Path(ellipseIn: rect), with: shading)
            case .square:
                dot.fill(Path(rect.insetBy(dx: radius * 0.12, dy: radius * 0.12)), with: shading)
            }
        }
    }

    /// The marker: a disc cut out of the dots (the card background shows through, whatever it is), a ring and a filled core
    /// in ink.
    private func drawMarker(at position: Double, in context: inout GraphicsContext, size: CGSize) {
        let radius = markerDiameter / 2
        let midX = min(max(size.width * position, radius), size.width - radius)
        let marker = CGRect(x: midX - radius, y: size.height / 2 - radius, width: markerDiameter, height: markerDiameter)
        var punch = context
        punch.blendMode = .destinationOut
        punch.fill(Path(ellipseIn: marker), with: .color(.black))
        let ink: GraphicsContext.Shading = isMonochrome ? .foreground : .color(PulsePalette.text)
        let lineWidth = max(markerDiameter / 10, 1.5)
        context.stroke(Path(ellipseIn: marker.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)), with: ink, lineWidth: lineWidth)
        let core = markerDiameter * 0.3
        context.fill(Path(ellipseIn: marker.insetBy(dx: core, dy: core)), with: ink)
    }

    // MARK: Rules

    /// The zone where a dot falls, from its position on the bar (0…1).
    nonisolated static func zone(for fraction: Double) -> Zone {
        let bounds = LoadGaugeGeometry.zoneBounds
        let index = (1..<bounds.count).first { fraction < bounds[$0] }.map { $0 - 1 } ?? Zone.allCases.count - 1
        return Zone(rawValue: index) ?? .risk
    }

    /// A ring when under-loaded, a dot elsewhere; in monochrome, a square in risk, which color no longer says.
    nonisolated static func shape(for zone: Zone, monochrome: Bool) -> DotShape {
        switch zone {
        case .underTraining: .ring
        case .optimal, .elevated: .disc
        case .risk: monochrome ? .square : .disc
        }
    }

    /// The ink of a dot in full color. The signal only for a lit risk dot.
    nonisolated static func color(for zone: Zone, lit: Bool) -> Color {
        switch zone {
        case .underTraining: PulsePalette.text2
        case .optimal: PulsePalette.text
        case .elevated: PulsePalette.warn
        case .risk: lit ? PulsePalette.signal : PulsePalette.warn
        }
    }

    /// The opacity of a dot: full once passed, pale beyond. In monochrome, caution stays set back from the optimal zone, like
    /// its gray in color.
    nonisolated static func opacity(for zone: Zone, lit: Bool, monochrome: Bool) -> Double {
        switch zone {
        case .underTraining: lit ? 0.9 : 0.45
        case .elevated where monochrome: lit ? 0.6 : 0.25
        case .optimal, .elevated, .risk: lit ? 1 : 0.4
        }
    }
}

#Preview("Barre de charge, couleur et monochrome") {
    VStack(spacing: 24) {
        LoadGaugeBar(ratio: 1.12)
        LoadGaugeBar(ratio: 1.7)
        LoadGaugeBar(ratio: nil)
        LoadGaugeBar(ratio: 1.7, dotCount: 20, markerDiameter: 12)
            .environment(\.pulseMonochrome, true)
            .foregroundStyle(.white)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PulsePalette.background)
}
