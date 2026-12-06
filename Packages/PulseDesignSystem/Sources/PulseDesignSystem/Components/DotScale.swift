import SwiftUI

/// Un repère chiffré sous un point d'une `DotScale` (« 20 », « 80 ans »).
public struct DotScaleLabel: Sendable, Equatable {
    public let index: Int
    public let text: String

    public init(index: Int, text: String) {
        self.index = index
        self.text = text
    }
}

/// Une échelle en rangée de points, dans le langage de la trame (comme `LoadGauge`) : des points pleins à l'encre jusqu'à la
/// valeur, pâles ensuite, un repère en anneau, et des repères chiffrés en mono sous leurs points. Aucune couleur de signal :
/// la valeur est simplement le dernier point plein. Décorative pour VoiceOver : la vue qui la pose dit la valeur en clair.
public struct DotScale: View {
    private static let ringDiameter: CGFloat = 12
    private static let labelGap: CGFloat = 6

    private let dots: [DotScaleDot]
    private let labels: [DotScaleLabel]
    private let background: Color
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    /// `background` : la couleur de la carte qui porte l'échelle, au centre de l'anneau.
    public init(dots: [DotScaleDot], labels: [DotScaleLabel] = [], background: Color = PulsePalette.surface) {
        self.dots = dots
        self.labels = labels
        self.background = background
    }

    public var body: some View {
        Canvas { context, size in
            guard !dots.isEmpty else { return }
            let step = size.width / CGFloat(dots.count)
            let radius = min(step * 0.32, 3.2)
            let ringRadius = min(step * 0.5, Self.ringDiameter / 2) - 0.75
            let midY = Self.ringDiameter / 2
            for (index, dot) in dots.enumerated() {
                let center = CGPoint(x: step * (CGFloat(index) + 0.5), y: midY)
                if dot == .ring || dot == .filledRing {
                    // L'anneau : contour à l'encre, centre de la couleur de la carte. Sur un point plein, le point reste au centre.
                    let ring = Path(ellipseIn: Self.circle(center, ringRadius))
                    context.fill(ring, with: .color(background))
                    context.stroke(ring, with: .color(PulsePalette.ink), lineWidth: 1.5)
                }
                switch dot {
                case .filled, .filledRing:
                    context.fill(Path(ellipseIn: Self.circle(center, radius)), with: .color(PulsePalette.ink))
                case .faint:
                    // Le pâle des points éteints de la jauge de charge.
                    context.fill(Path(ellipseIn: Self.circle(center, radius)), with: .color(PulsePalette.text2.opacity(0.45)))
                case .ring:
                    break
                }
            }
            drawLabels(in: &context, step: step, radius: radius)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var height: CGFloat {
        labels.isEmpty ? Self.ringDiameter : Self.ringDiameter + Self.labelGap + labelSize * 1.3
    }

    /// Chaque repère est centré sous son point ; le premier et le dernier s'alignent sur le bord de leur point, pour rester
    /// dans la rangée.
    private func drawLabels(in context: inout GraphicsContext, step: CGFloat, radius: CGFloat) {
        let top = Self.ringDiameter + Self.labelGap
        for label in labels where dots.indices.contains(label.index) {
            let text = Text(label.text)
                .font(.system(size: labelSize, design: .monospaced))
                .foregroundStyle(PulsePalette.muted)
            let centerX = step * (CGFloat(label.index) + 0.5)
            if label.index == 0 {
                context.draw(text, at: CGPoint(x: centerX - radius, y: top), anchor: .topLeading)
            } else if label.index == dots.count - 1 {
                context.draw(text, at: CGPoint(x: centerX + radius, y: top), anchor: .topTrailing)
            } else {
                context.draw(text, at: CGPoint(x: centerX, y: top), anchor: .top)
            }
        }
    }

    private static func circle(_ center: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
    }
}

#Preview("Échelle en points") {
    let labels = [DotScaleLabel(index: 0, text: "20"), DotScaleLabel(index: 10, text: "40"), DotScaleLabel(index: 20, text: "60"),
                  DotScaleLabel(index: 30, text: "80 ans")]
    VStack(spacing: 28) {
        ForEach([(32, 36), (40, 36), (36, 36), (20, 17), (80, 60)], id: \.0) { value, marker in
            DotScale(dots: DotScaleGeometry.dots(filledThrough: value, marker: marker, range: 20...80, step: 2), labels: labels)
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PulsePalette.surface)
}
