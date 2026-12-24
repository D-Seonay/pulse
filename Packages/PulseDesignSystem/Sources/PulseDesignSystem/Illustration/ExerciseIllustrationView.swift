import PulseDomain
import SwiftUI

/// The illustration of an exercise (#183): a halftone dot figure that does the movement in a loop, from start to end and
/// back. With « Réduire les animations », the two positions side by side, still. As a thumbnail, the start pose as a
/// solid figure, which VoiceOver ignores (the line that holds it is already read). The loop pauses off screen (scrolling
/// included) and, with `loops`, stops on the start pose after that number of round trips.
public struct ExerciseIllustrationView: View {
    public enum Style: Sendable {
        case animated
        case still
        case thumbnail
    }

    /// One full round trip, pauses included.
    nonisolated static let period = 2.8

    private let scene: IllustrationScene
    private let style: Style
    private let loops: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `loops`: the number of round trips before stopping (in a session); `nil` to loop as long as the view is visible.
    public init(illustration: ExerciseIllustration, equipment: Equipment, highlighted: [Muscle] = [], style: Style = .animated,
                loops: Int? = nil) {
        scene = IllustrationScene(illustration: illustration, equipment: equipment, highlighted: Set(highlighted))
        self.style = style
        self.loops = loops
    }

    private var illustration: ExerciseIllustration { scene.illustration }

    public var body: some View {
        switch style {
        case .thumbnail:
            canvas(progress: 0, fill: .solid)
                .aspectRatio(PoseCanvas.width / PoseCanvas.height, contentMode: .fit)
                .accessibilityHidden(true)
        case .still:
            canvas(progress: 0, fill: .halftone)
                .aspectRatio(PoseCanvas.width / PoseCanvas.height, contentMode: .fit)
                .modifier(SpokenImage(label: Self.spokenLabel(illustration)))
        case .animated:
            animated
                .modifier(SpokenImage(label: Self.spokenLabel(illustration)))
        }
    }

    @ViewBuilder
    private var animated: some View {
        if reduceMotion {
            HStack(spacing: 4) {
                canvas(progress: 0, fill: .halftone)
                    .aspectRatio(PoseCanvas.width / PoseCanvas.height, contentMode: .fit)
                Image(systemName: "arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                canvas(progress: 1, fill: .halftone)
                    .aspectRatio(PoseCanvas.width / PoseCanvas.height, contentMode: .fit)
            }
        } else {
            IllustrationLoop(scene: scene, loops: loops)
                .aspectRatio(PoseCanvas.width / PoseCanvas.height, contentMode: .fit)
        }
    }

    private func canvas(progress: Double, fill: IllustrationRenderer.Fill) -> some View {
        IllustrationCanvas(scene: scene, progress: progress, fill: fill)
    }

    /// True when `loops` round trips have been played since appearing; never without a limit.
    nonisolated static func isFinished(elapsed: Double, loops: Int?) -> Bool {
        guard let loops else { return false }
        return elapsed >= period * Double(loops)
    }

    /// Where the loop is at `seconds`: a pause at the start, the smooth way out, a pause at the end, the way back.
    nonisolated static func phase(at seconds: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        let cycle = seconds.truncatingRemainder(dividingBy: period) / period
        let position = cycle < 0 ? cycle + 1 : cycle
        func ease(_ value: Double) -> Double {
            let clamped = min(max(value, 0), 1)
            return clamped * clamped * (3 - 2 * clamped)
        }
        switch position {
        case ..<0.08: return 0
        case ..<0.46: return ease((position - 0.08) / 0.38)
        case ..<0.54: return 1
        case ..<0.92: return 1 - ease((position - 0.54) / 0.38)
        default: return 0
        }
    }

    /// « Illustration du mouvement : allongé sur un banc, … ».
    nonisolated public static func spokenLabel(_ illustration: ExerciseIllustration) -> String {
        String(localized: "Illustration du mouvement : \(illustration.description.localized)", bundle: .module)
    }
}

private struct SpokenImage: ViewModifier {
    let label: String

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isImage)
    }
}

private struct IllustrationCanvas: View {
    let scene: IllustrationScene
    let progress: Double
    let fill: IllustrationRenderer.Fill

    var body: some View {
        Canvas { context, size in
            IllustrationRenderer.draw(scene, progress: progress, fill: fill, in: &context, size: size)
        }
        .clipped()
    }
}

/// The animated loop: the clock only runs if the view is on screen and its round trips are not used up.
private struct IllustrationLoop: View {
    let scene: IllustrationScene
    let loops: Int?
    @State private var isVisible = true
    @State private var isFinished = false
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isVisible || isFinished)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            let progress = isFinished || ExerciseIllustrationView.isFinished(elapsed: elapsed, loops: loops)
                ? 0 : ExerciseIllustrationView.phase(at: elapsed)
            IllustrationCanvas(scene: scene, progress: progress, fill: .halftone)
        }
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .task(id: isVisible) {
            guard isVisible else { return }
            start = Date()
            isFinished = false
            guard let loops else { return }
            try? await Task.sleep(for: .seconds(ExerciseIllustrationView.period * Double(loops)))
            if !Task.isCancelled { isFinished = true }
        }
    }
}
