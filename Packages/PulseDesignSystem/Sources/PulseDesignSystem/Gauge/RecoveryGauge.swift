import PulseDomain
import SwiftUI

/// The recovery gauge: the bezel of a stopwatch. Ticks over 240° light up to the score, brighter and brighter, like a
/// trail of light; they take the gray of fatigue or the signal color of overreaching. A short needle marks the score,
/// and the score is shown in the center in large thin digits.
/// The color of the text and of the unlit ticks follows the `foregroundStyle` of the environment.
/// `cardColor` outlines the needle: the background the gauge sits on.
/// `animatesReveal` at `false` puts the marker on the score right away: WidgetKit renders a still image, with no `onAppear` or animation.
/// `accessibilityLabel` replaces the spoken label (for example to add « estimé »).
public struct RecoveryGauge: View {
    public enum Style: Sendable {
        case large
        case compact

        var lineWidth: CGFloat {
            switch self {
            case .large: 3
            case .compact: 2.2
            }
        }

        /// The number of ticks on the arc: one every 2.5 points in large, every 5 points in compact.
        var tickCount: Int {
            switch self {
            case .large: 41
            case .compact: 21
            }
        }

        /// The length of a tick, as a share of the dial side.
        var tickLength: CGFloat {
            switch self {
            case .large: 0.075
            case .compact: 0.085
            }
        }

        var idealWidth: CGFloat {
            switch self {
            case .large: 240
            case .compact: 116
            }
        }

        /// The size of the score as a share of the dial side: thin digits are wide, so they sit a little lower.
        var scoreScale: CGFloat {
            switch self {
            case .large: 0.32
            case .compact: 0.32
            }
        }

        var showsCaption: Bool { self == .large }
    }

    private let score: Double?
    private let category: RecoveryCategory?
    private let style: Style
    private let cardColor: Color
    private let animatesReveal: Bool
    private let accessibilityText: String?

    @State private var shownScore: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    /// « sur 100 » grows with Dynamic Type, up to 1.5 times: the score itself stays sized by the dial (large digits).
    @ScaledMetric(relativeTo: .caption2) private var captionScale: CGFloat = 1
    /// The large dial grows with Dynamic Type, up to the width it is given: the score, sized by the dial, follows the text
    /// size with it (#356). At the default size, `idealWidth`. The compact dial keeps the size of its widget.
    @ScaledMetric(relativeTo: .largeTitle) private var dialScale: CGFloat = 1

    public init(
        score: Double?,
        category: RecoveryCategory?,
        style: Style,
        cardColor: Color = PulsePalette.opal,
        animatesReveal: Bool = true,
        accessibilityLabel: String? = nil
    ) {
        self.score = score
        self.category = category
        self.style = style
        self.cardColor = cardColor
        self.animatesReveal = animatesReveal
        accessibilityText = accessibilityLabel
        _shownScore = State(initialValue: Self.initialScore(score: score, animatesReveal: animatesReveal))
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height * 4 / 3)
            ZStack(alignment: .top) {
                dial(side: side)
                    .frame(width: side, height: side)
                scoreLabel(side: side)
                    .frame(width: side, height: side * 0.75, alignment: .center)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .frame(maxWidth: style == .large ? style.idealWidth * dialScale : style.idealWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText ?? Self.accessibilityLabel(score: score, category: category))
        .onAppear(perform: reveal)
        .onChange(of: score) { reveal() }
    }

    // MARK: Dial

    private func dial(side: CGFloat) -> some View {
        let length = side * style.tickLength
        let fraction = GaugeGeometry.fraction(for: shownScore)
        return ZStack {
            TickRing(from: 0, to: 1, count: style.tickCount, length: length, inset: style.lineWidth / 2)
                .stroke(.foreground, style: strokeStyle)
                .opacity(0.16)
            if score != nil {
                TickRing(from: 0, to: fraction, count: style.tickCount, length: length, inset: style.lineWidth / 2)
                    .stroke(trail(to: fraction), style: strokeStyle)
                    // A glow on black; on paper, the ink does not need one.
                    .shadow(color: toneColor.opacity(colorScheme == .dark ? 0.55 : 0), radius: side * 0.025)
                Needle(fraction: fraction, length: length * 2.1, inset: style.lineWidth / 2)
                    .stroke(cardColor.opacity(0.7), style: StrokeStyle(lineWidth: style.lineWidth * 3.2, lineCap: .round))
                Needle(fraction: fraction, length: length * 2.1, inset: style.lineWidth / 2)
                    .stroke(.foreground, style: StrokeStyle(lineWidth: style.lineWidth * 1.6, lineCap: .round))
            }
        }
    }

    private var strokeStyle: StrokeStyle {
        StrokeStyle(lineWidth: style.lineWidth, lineCap: .round)
    }

    /// The category tint: white when fit, gray when tired, signal color when overreaching.
    private var toneColor: Color {
        category?.tone.color(onOpal: false) ?? PulsePalette.ok
    }

    /// The trail: the ticks light up from the start of the arc to the score, where they take the full tint.
    private func trail(to fraction: Double) -> AngularGradient {
        let end = max(fraction, 0.001)
        return AngularGradient(
            stops: [
                .init(color: toneColor.opacity(0.18), location: 0),
                .init(color: toneColor.opacity(0.55), location: end * 0.6),
                .init(color: toneColor, location: end),
                .init(color: toneColor, location: 1)
            ],
            center: .center,
            startAngle: .degrees(GaugeGeometry.startDegrees),
            endAngle: .degrees(GaugeGeometry.startDegrees + GaugeGeometry.sweepDegrees)
        )
    }

    // MARK: Score

    private func scoreLabel(side: CGFloat) -> some View {
        VStack(spacing: side * 0.026) {
            Text(verbatim: Self.roundedScore(score).map(String.init) ?? PulseFormat.dash)
                .font(PulseFont.score(size: side * style.scoreScale))
                // A new score rolls the digits instead of replacing them at once.
                .pulseNumericTransition(value: Double(Self.roundedScore(score) ?? 0))
                .pulseAnimation(.snappy, value: Self.roundedScore(score))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if style.showsCaption {
                Text(String(localized: "sur 100", bundle: .module))
                    .font(.system(size: max(10, side * 0.045) * min(captionScale, 1.5), weight: .medium, design: .monospaced))
                    .textCase(.uppercase)
                    .tracking(1.6)
                    .foregroundStyle(PulsePalette.opalMuted)
            }
        }
        .padding(.top, side * 0.15)
    }

    // MARK: Animation

    private func reveal() {
        let target = Self.initialScore(score: score, animatesReveal: false)
        if reduceMotion || !animatesReveal {
            shownScore = target
        } else {
            PulseMotion.perform(.spring(response: 1.1, dampingFraction: 0.82), reduceMotion: reduceMotion) { shownScore = target }
        }
    }

    /// The score where the marker sits at first render, clamped to 0…100: 0 if the gauge animates afterwards, otherwise the score itself.
    nonisolated static func initialScore(score: Double?, animatesReveal: Bool) -> Double {
        guard !animatesReveal, let score, score.isFinite else { return 0 }
        return min(max(score, 0), 100)
    }

    // MARK: Accessibility

    /// The whole score, clamped to 0…100; `nil` without a score or if it is not finite.
    nonisolated static func roundedScore(_ score: Double?) -> Int? {
        guard let score, score.isFinite else { return nil }
        return Int(min(max(score, 0), 100).rounded())
    }

    nonisolated public static func accessibilityLabel(score: Double?, category: RecoveryCategory?) -> String {
        guard let value = roundedScore(score) else {
            return String(localized: "Récupération pas encore calculée", bundle: .module)
        }
        guard let category else {
            return String(localized: "Récupération \(value) sur 100", bundle: .module)
        }
        let name = category.localizedName.lowercased()
        return String(localized: "Récupération \(value) sur 100, \(name)", bundle: .module)
    }
}

private struct GaugePreviewRow: View {
    let style: RecoveryGauge.Style
    let cardColor: Color

    var body: some View {
        VStack(spacing: 18) {
            RecoveryGauge(score: 12, category: .overreached, style: style, cardColor: cardColor)
            RecoveryGauge(score: 58, category: .moderateFatigue, style: style, cardColor: cardColor)
            RecoveryGauge(score: 94, category: .optimal, style: style, cardColor: cardColor)
            RecoveryGauge(score: nil, category: nil, style: style, cardColor: cardColor)
        }
    }
}

#Preview("Large, on the halftone slab") {
    ScrollView {
        OpalCard(heat: 70) { GaugePreviewRow(style: .large, cardColor: PulsePalette.opal).frame(maxWidth: .infinity) }
            .padding()
    }
    .background(PulsePalette.background)
}

#Preview("Accessibility 3") {
    OpalCard(heat: 70) {
        RecoveryGauge(score: 58, category: .moderateFatigue, style: .large, cardColor: PulsePalette.opal)
            .frame(maxWidth: .infinity)
    }
    .padding()
    .background(PulsePalette.background)
    .dynamicTypeSize(.accessibility3)
}

#Preview("Compact, on a dark background") {
    GaugePreviewRow(style: .compact, cardColor: PulsePalette.surface)
        .foregroundStyle(PulsePalette.text)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PulsePalette.surface)
}
