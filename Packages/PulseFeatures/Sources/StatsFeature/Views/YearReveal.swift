import PulseDesignSystem
import SwiftUI

extension EnvironmentValues {
    /// Whether the review page that contains the view is the one being looked at. `nil` outside the review screen (previews,
    /// renders): everything is shown at once, without animation.
    @Entry var yearRevealActive: Bool?
}

/// The entrance of a piece of a review page, in a storytelling way: when the page comes on screen, each piece rises by a
/// few points, comes out of the blur and appears, a little after the one before it (`order`). `content` receives the progress
/// (0…1) to count a figure up, fill a bar or sweep the grid at the same pace. When the page leaves the screen, everything
/// goes back to the start to replay on return. With « Réduire les animations », everything is there at once.
struct YearReveal<Content: View>: View {
    let order: Int
    let duration: Double
    @ViewBuilder let content: (Double) -> Content

    @Environment(\.yearRevealActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// `nil` while the page has played nothing: the view then starts from 0 in the review screen, from 1 elsewhere.
    @State private var progress: Double?

    init(order: Int, duration: Double = 1.1, @ViewBuilder content: @escaping (Double) -> Content) {
        self.order = order
        self.duration = duration
        self.content = content
    }

    var body: some View {
        YearRevealFrame(progress: progress ?? (active == true && !reduceMotion ? 0 : 1), content: content)
            .onChange(of: active, initial: true) { _, isActive in
                guard let isActive else { return }
                if reduceMotion {
                    progress = 1
                } else if isActive {
                    // A curve that starts fast and settles slowly: the figures rush then stop.
                    withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: duration).delay(YearRevealTiming.delay(order))) {
                        progress = 1
                    }
                } else {
                    var reset = Transaction(animation: nil)
                    reset.disablesAnimations = true
                    withTransaction(reset) { progress = 0 }
                }
            }
    }
}

/// The entrance delays: a beat for the page to settle after the sweep, then one piece every 90 ms.
enum YearRevealTiming {
    /// The duration of a counting figure: longer than an entrance, so the last figures can be seen settling.
    static let countDuration = 1.6

    static func delay(_ order: Int) -> Double {
        0.12 + 0.09 * Double(max(order, 0))
    }
}

/// The drawing of a step of the entrance: animatable, it redraws `content` on every frame with the current progress.
private struct YearRevealFrame<Content: View>: View, Animatable {
    var progress: Double
    let content: (Double) -> Content

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        content(clamped)
            .opacity(min(1, clamped * 2.5))
            .offset(y: 22 * (1 - clamped))
            .blur(radius: 8 * max(0, 1 - clamped * 1.6))
    }
}

extension View {
    /// The entrance of the view on its review page, at rank `order` (see `YearReveal`).
    func yearReveal(_ order: Int) -> some View {
        YearReveal(order: order) { _ in self }
    }
}
