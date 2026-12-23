import PulseDesignSystem
import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Touch

/// The session buttons sink under the finger. No haptic tick here: the gesture that follows (key, validation) has its own.
struct LivePressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.93

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .pulseAnimation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Breathing

private struct BreathingModifier: ViewModifier {
    let isOn: Bool
    let glow: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if isOn && !reduceMotion {
            content.phaseAnimator([false, true]) { view, phase in
                view
                    .scaleEffect(phase ? 1.05 : 1)
                    .shadow(color: glow.opacity(phase ? 0.5 : 0.12), radius: phase ? 14 : 4)
            } animation: { _ in
                .easeInOut(duration: 1.1)
            }
        } else {
            content
        }
    }
}

extension View {
    /// A slow breathing (scale and glow) while `isOn` is true; nothing with « Réduire les animations ».
    func breathing(_ isOn: Bool, glow: Color) -> some View {
        modifier(BreathingModifier(isOn: isOn, glow: glow))
    }
}

// MARK: - Validation burst

private struct BurstValues {
    var scale: CGFloat = 1
    var opacity: Double = 0
}

private struct ValidationBurstModifier<S: Shape>: ViewModifier {
    let trigger: Int
    let shape: S
    let color: Color
    let style: Style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Style {
        /// A ring that widens and fades, around the checkmark.
        case ring
        /// A veil that lights up then goes out, across the whole row.
        case flash
    }

    func body(content: Content) -> some View {
        content.overlay {
            if !reduceMotion {
                shapeLayer
                    .keyframeAnimator(initialValue: BurstValues(), trigger: trigger) { view, value in
                        view.scaleEffect(value.scale).opacity(value.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(style == .ring ? 0.8 : 1, duration: 0.02)
                            CubicKeyframe(0, duration: style == .ring ? 0.5 : 0.7)
                        }
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(1, duration: 0.02)
                            CubicKeyframe(style == .ring ? 1.75 : 1, duration: 0.5)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var shapeLayer: some View {
        switch style {
        case .ring: shape.stroke(color, lineWidth: 2)
        case .flash: shape.fill(color)
        }
    }
}

extension View {
    /// A ring that bursts out of the view each time `trigger` changes (a validated set).
    func validationRing(trigger: Int, color: Color) -> some View {
        modifier(ValidationBurstModifier(trigger: trigger, shape: Circle(), color: color, style: .ring))
    }

    /// A brief veil over the view each time `trigger` changes.
    func validationFlash(trigger: Int, color: Color, in shape: some Shape) -> some View {
        modifier(ValidationBurstModifier(trigger: trigger, shape: shape, color: color, style: .flash))
    }
}

// MARK: - Session progress

/// A bar of segments under the stats, one per working set: done ones in ink, the others as a hairline. Beyond
/// 40 sets, the segments would become hairs: the bar is then continuous. Silent, the stats already say
/// « 4 séries faites sur 14 ».
struct SessionProgressBar: View {
    static let maxSegments = 40

    let done: Int
    let planned: Int

    var body: some View {
        Group {
            if planned <= Self.maxSegments {
                HStack(spacing: 3) {
                    ForEach(0..<max(planned, 1), id: \.self) { index in
                        Capsule()
                            .fill(index < done ? PulsePalette.text : PulsePalette.line)
                            // The last segment lights up for a moment, taller than the others.
                            .scaleEffect(y: index == done - 1 ? 1.6 : 1)
                    }
                }
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(PulsePalette.line)
                        Capsule()
                            .fill(PulsePalette.text)
                            .frame(width: proxy.size.width * Self.fraction(done: done, planned: planned))
                    }
                }
            }
        }
        .frame(height: 4)
        .pulseAnimation(.spring(response: 0.45, dampingFraction: 0.7), value: done)
        .pulseAnimation(.spring(response: 0.45, dampingFraction: 0.8), value: planned)
        .accessibilityHidden(true)
    }

    nonisolated static func fraction(done: Int, planned: Int) -> CGFloat {
        guard planned > 0 else { return 0 }
        return min(1, max(0, CGFloat(done) / CGFloat(planned)))
    }
}

// MARK: - Exercise progress

/// A card's ring: the exercise's checked sets over all its sets, « 2/3 » in the middle. Filled, checked and bouncing once
/// everything is done.
struct ExerciseProgressRing: View {
    let done: Int
    let total: Int
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 34

    private var isComplete: Bool { total > 0 && done >= total }

    var body: some View {
        ZStack {
            Circle().stroke(PulsePalette.line, lineWidth: 3)
            Circle()
                .trim(from: 0, to: SessionProgressBar.fraction(done: done, planned: total))
                .stroke(PulsePalette.text, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .fill(PulsePalette.text)
                .scaleEffect(isComplete ? 1 : 0.2)
                .opacity(isComplete ? 1 : 0)
            if isComplete {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.4, weight: .black))
                    .foregroundStyle(PulsePalette.liveBackground)
                    .pulseTransition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                Text(Self.countText(done: done, total: total))
                    // A third of the disc, at least 12 pt: « 2/3 » stays legible without widening the header.
                    .font(.system(size: max(12, size * 0.34), weight: .bold).monospacedDigit())
                    .foregroundStyle(done > 0 ? PulsePalette.text : PulsePalette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 3)
                    .pulseNumericTransition(value: Double(done))
            }
        }
        .frame(width: min(size, 52), height: min(size, 52))
        .pulseAnimation(.spring(response: 0.4, dampingFraction: 0.55), value: done)
        .pulseAnimation(.spring(response: 0.4, dampingFraction: 0.55), value: isComplete)
    }

    /// « 2/3 »: the sets done over all the exercise's sets. The count alone did not say how many were left.
    nonisolated static func countText(done: Int, total: Int) -> String {
        "\(done)/\(total)"
    }
}

// MARK: - Swipe icon

/// The icon of a swipe action, in its own color. iOS paints the icons of swipe actions white and ignores
/// `foregroundStyle`: the image is rendered in advance in its original color (`alwaysOriginal`), resolved dark like the
/// session screen. VoiceOver reads `title`.
struct LiveSwipeIcon: View {
    let systemName: String
    let title: String
    let color: Color

    init(_ systemName: String, title: String, color: Color) {
        self.systemName = systemName
        self.title = title
        self.color = color
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            icon
        }
        .labelStyle(.iconOnly)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var icon: some View {
        #if os(iOS)
        if let image = Self.coloredSymbol(systemName, color: color) {
            Image(uiImage: image)
        } else {
            Image(systemName: systemName)
        }
        #else
        Image(systemName: systemName).foregroundStyle(color)
        #endif
    }

    #if os(iOS)
    private static func coloredSymbol(_ name: String, color: Color) -> UIImage? {
        let configuration = UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        return UIImage(systemName: name, withConfiguration: configuration)?
            .withTintColor(resolved, renderingMode: .alwaysOriginal)
    }
    #endif
}
