import PulseDomain
import SwiftUI

/// L'illustration d'un exercice (#183) : une silhouette en trame de points qui fait le mouvement en boucle, du départ à
/// l'arrivée et retour. Avec « Réduire les animations », les deux positions côte à côte, fixes. En vignette, la pose de départ
/// en silhouette pleine, que VoiceOver ignore (la ligne qui la porte se lit déjà).
public struct ExerciseIllustrationView: View {
    public enum Style: Sendable {
        case animated
        case still
        case thumbnail
    }

    /// Un aller-retour complet, pauses comprises.
    nonisolated static let period = 2.8

    private let illustration: ExerciseIllustration
    private let equipment: Equipment
    private let highlighted: Set<Muscle>
    private let style: Style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(illustration: ExerciseIllustration, equipment: Equipment, highlighted: [Muscle] = [], style: Style = .animated) {
        self.illustration = illustration
        self.equipment = equipment
        self.highlighted = Set(highlighted)
        self.style = style
    }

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
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                canvas(progress: Self.phase(at: timeline.date.timeIntervalSinceReferenceDate), fill: .halftone)
            }
            .aspectRatio(PoseCanvas.width / PoseCanvas.height, contentMode: .fit)
        }
    }

    private func canvas(progress: Double, fill: IllustrationRenderer.Fill) -> some View {
        Canvas { context, size in
            IllustrationRenderer.draw(illustration, progress: progress, equipment: equipment, highlighted: highlighted, fill: fill,
                                      in: &context, size: size)
        }
        .clipped()
    }

    /// Où en est la boucle à `seconds` : une pause au départ, l'aller en douceur, une pause à l'arrivée, le retour.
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
