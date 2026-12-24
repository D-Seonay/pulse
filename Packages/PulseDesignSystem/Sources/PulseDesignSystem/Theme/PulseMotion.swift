import SwiftUI

/// The motion of the app, subject to the « Réduire les animations » setting. Every animation and every transition goes
/// through here: with the setting on, an animation disappears, a transition becomes a fade and numbers change without rolling.
public enum PulseMotion {
    /// The animation to play: none when « Réduire les animations » is on.
    public static func resolved(_ animation: Animation?, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// The transition to play: a plain fade when « Réduire les animations » is on.
    public static func resolved(_ transition: AnyTransition, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : transition
    }

    /// Replaces `withAnimation`: the change happens without animation when « Réduire les animations » is on. An animation
    /// in progress is then stopped, as with `withAnimation(nil)`.
    public static func perform(_ animation: Animation?, reduceMotion: Bool, _ body: () -> Void) {
        withAnimation(resolved(animation, reduceMotion: reduceMotion), body)
    }
}

private struct PulseAnimationModifier<Value: Equatable>: ViewModifier {
    let animation: Animation?
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(PulseMotion.resolved(animation, reduceMotion: reduceMotion), value: value)
    }
}

private struct PulseTransitionModifier: ViewModifier {
    let transition: AnyTransition
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transition(PulseMotion.resolved(transition, reduceMotion: reduceMotion))
    }
}

private struct PulseNumericTransitionModifier: ViewModifier {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.contentTransition(reduceMotion ? .identity : .numericText(value: value))
    }
}

public extension View {
    /// `animation(_:value:)`, without animation when « Réduire les animations » is on.
    func pulseAnimation(_ animation: Animation?, value: some Equatable) -> some View {
        modifier(PulseAnimationModifier(animation: animation, value: value))
    }

    /// `transition(_:)`, reduced to a fade when « Réduire les animations » is on.
    func pulseTransition(_ transition: AnyTransition) -> some View {
        modifier(PulseTransitionModifier(transition: transition))
    }

    /// Makes the numbers roll when `value` changes, except when « Réduire les animations » is on.
    func pulseNumericTransition(value: Double) -> some View {
        modifier(PulseNumericTransitionModifier(value: value))
    }
}

// MARK: - Staggered entrance

/// Entrance timing for blocks that rise into place one after the other when a screen appears.
public enum PulseEntrance {
    /// Delay before the first block moves, so it starts once the screen transition is under way.
    public static let initialDelay: Double = 0.08
    /// Gap between two consecutive blocks.
    public static let step: Double = 0.06
    /// Blocks past this rank share its delay: a long form must not keep the reader waiting.
    public static let maxOrder = 6
    /// Vertical distance a block travels, in points.
    public static let offset: CGFloat = 14

    /// The delay of the block at `order`, capped at `maxOrder`; a negative order counts as the first block.
    public static func delay(order: Int) -> Double {
        initialDelay + Double(min(max(order, 0), maxOrder)) * step
    }
}

private struct PulseEntranceModifier: ViewModifier {
    let order: Int
    let isEnabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false

    func body(content: Content) -> some View {
        let shown = isVisible || !isEnabled || reduceMotion
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : PulseEntrance.offset)
            .onAppear {
                guard !isVisible else { return }
                guard isEnabled, !reduceMotion else {
                    isVisible = true
                    return
                }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86).delay(PulseEntrance.delay(order: order))) {
                    isVisible = true
                }
            }
    }
}

public extension View {
    /// Fades the view in and lifts it into place when it appears, after the delay of its rank (`order`, from 0).
    /// Shown at once when `isEnabled` is false or when « Réduire les animations » is on.
    func pulseEntrance(order: Int, isEnabled: Bool = true) -> some View {
        modifier(PulseEntranceModifier(order: order, isEnabled: isEnabled))
    }
}
