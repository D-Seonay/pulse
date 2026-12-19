import SwiftUI

/// La barre de charge d'entraînement (ratio 7 j / 28 j) en rangée de points, la même dans l'app (`LoadGauge`) et dans les
/// widgets : creux en sous-charge, pleins dans la zone optimale, gris en vigilance, du signal dans le risque. Les points déjà
/// parcourus s'allument et un anneau détouré marque le ratio. Éteints, les points du risque restent gris : le signal ne
/// s'allume que si le ratio entre dans le risque.
///
/// Avec `pulseMonochrome` (widget teinté, transparent, en veille), tout s'écrit à l'encre du premier plan : l'anneau, le point et
/// le carré distinguent sous-charge, zone optimale et risque, une opacité plus basse la vigilance.
public struct LoadGaugeBar: View {
    /// Les zones de `LoadGaugeGeometry.zoneBounds`, dans l'ordre de la barre.
    enum Zone: Int, CaseIterable, Sendable {
        case underTraining
        case optimal
        case elevated
        case risk
    }

    /// La forme d'un point de la barre.
    enum DotShape: Sendable, Equatable {
        case ring
        case disc
        case square
    }

    private let ratio: Double?
    private let dotCount: Int
    private let markerDiameter: CGFloat
    @Environment(\.pulseMonochrome) private var isMonochrome

    /// `ratio` à `nil` : pas encore de ratio, la barre reste éteinte et sans repère. `markerDiameter` donne aussi sa hauteur.
    public init(ratio: Double?, dotCount: Int = 34, markerDiameter: CGFloat = 20) {
        self.ratio = ratio
        self.dotCount = max(dotCount, 1)
        self.markerDiameter = markerDiameter
    }

    public var body: some View {
        Canvas { context, size in
            // Un calque à part : le repère y découpe les points sans percer ce qui est posé sous la barre.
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

    /// La place du ratio sur la barre, entre 0 et 1 ; `nil` sans ratio.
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

    /// Le repère : un disque découpé dans les points (le fond de la carte passe au travers, quel qu'il soit), un anneau et un
    /// cœur plein à l'encre.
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

    // MARK: Règles

    /// La zone où tombe un point, d'après sa place sur la barre (0…1).
    nonisolated static func zone(for fraction: Double) -> Zone {
        let bounds = LoadGaugeGeometry.zoneBounds
        let index = (1..<bounds.count).first { fraction < bounds[$0] }.map { $0 - 1 } ?? Zone.allCases.count - 1
        return Zone(rawValue: index) ?? .risk
    }

    /// Un anneau en sous-charge, un point ailleurs ; en monochrome, un carré dans le risque, que la couleur ne dit plus.
    nonisolated static func shape(for zone: Zone, monochrome: Bool) -> DotShape {
        switch zone {
        case .underTraining: .ring
        case .optimal, .elevated: .disc
        case .risk: monochrome ? .square : .disc
        }
    }

    /// L'encre d'un point en couleur pleine. Le signal seulement pour un point du risque allumé.
    nonisolated static func color(for zone: Zone, lit: Bool) -> Color {
        switch zone {
        case .underTraining: PulsePalette.text2
        case .optimal: PulsePalette.text
        case .elevated: PulsePalette.warn
        case .risk: lit ? PulsePalette.signal : PulsePalette.warn
        }
    }

    /// L'opacité d'un point : pleine une fois parcouru, pâle au-delà. En monochrome, la vigilance reste en retrait de la zone
    /// optimale, comme son gris en couleur.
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
