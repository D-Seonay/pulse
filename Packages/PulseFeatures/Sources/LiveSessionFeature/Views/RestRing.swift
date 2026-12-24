import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The rest ring and the time left, shared by the banner (small) and the full screen (large, issue #184). The ring
/// empties with the rest, in an accent gradient; the last 5 seconds turn to the signal color and the ring pulses every second, except
/// with « Réduire les animations ». The computations are those of `RestBanner` (`remainingFraction`, `isEnding`, `secondsLeft`).
/// VoiceOver reads a single element: « Repos restant », and the time in words.
struct RestRing: View {
    let rest: LiveRest
    let now: Date
    let diameter: CGFloat
    let lineWidth: CGFloat
    /// The font of the time left: `PulseFont.value`, reduced as needed to fit in the ring.
    let font: Font
    @Environment(\.pulseTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        let fraction = RestBanner.remainingFraction(of: rest, at: now)
        // The last seconds turn to the signal color, the only color of the app, and the ring pulses every second.
        let isEnding = RestBanner.isEnding(rest, at: now)
        let stroke = isEnding ? AnyShapeStyle(PulsePalette.signal)
            : AnyShapeStyle(AngularGradient(colors: [Color(palette.accent), Color(palette.accent2)], center: .center))
        ZStack {
            Circle().stroke(PulsePalette.line, lineWidth: lineWidth).accessibilityHidden(true)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(stroke, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .shadow(color: (isEnding ? PulsePalette.signal : Color(palette.accent2)).opacity(0.6), radius: lineWidth)
                .rotationEffect(.degrees(-90))
                .pulseAnimation(.linear(duration: 1), value: fraction)
                .accessibilityHidden(true)
            Text(timerInterval: rest.startedAt...rest.endsAt, pauseTime: nil, countsDown: true, showsHours: false)
                .font(font)
                .foregroundStyle(isEnding ? PulsePalette.signal : PulsePalette.text)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(lineWidth + 2)
        }
        .frame(width: diameter, height: diameter)
        .phaseAnimator([false, true], trigger: isEnding ? RestBanner.secondsLeft(of: rest, at: now) : 0) { view, phase in
            view.scaleEffect(phase && isEnding && !reduceMotion ? 1.08 : 1)
        } animation: { phase in
            phase ? .spring(response: 0.18, dampingFraction: 0.5) : .easeOut(duration: 0.35)
        }
        .pulseAnimation(.easeInOut(duration: 0.3), value: isEnding)
        // The time left said in words, once per second: « 1 minute 30 ».
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Repos restant", bundle: .module))
        .accessibilityValue(RestBanner.remainingSpokenText(of: rest, at: now))
        .accessibilityAddTraits(.updatesFrequently)
    }
}
